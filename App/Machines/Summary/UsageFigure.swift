import Foundation
import ProxmoxKit

/// What a tile says of one measure, now: `8,3 Go`, `sur 10 Go`.
nonisolated struct UsageFigure: Equatable {
    let value: String
    let note: String
    /// 0 to 1. `nil` when the value is not a share of anything known.
    let share: Double?
    /// What the share is of, when the note does not say it.
    var reference: String?
}

nonisolated extension UsageFigure {
    /// - Parameter lastHour: gives the speeds, which Proxmox averages every minute.
    init(_ metric: Metric, of machine: Machine, lastHour: [UsageSample], now: Date) {
        let limits = machine.limits
        switch (metric, machine.situation) {
        case (_, .unknown):
            self.init(value: "–", note: "pas de nouvelles du serveur", share: nil)
        // Full or not, a disk stays when the machine is off.
        case (.disk, .off), (.disk, .starting):
            self.init(value: Amount.text(limits.disk), note: "au total", share: nil)
        case (.network, .starting):
            self.init(value: "–", note: "pas encore mesuré", share: nil)
        case (.processor, let situation):
            let share = situation.load?.processor ?? 0
            self.init(value: situation.isStarting ? "–" : Amount.percent(share), note: "sur \(Self.cores(limits.cores))", share: share)
        case (.memory, let situation):
            let used = situation.load?.memory ?? 0
            self.init(value: situation.isStarting ? "–" : Amount.text(used), of: Usage(used: used, total: limits.memory))
            // From version 9, Proxmox also says what it takes with all that runs it.
            if let held = situation.load?.memoryOnHost, held != used { reference = "\(Amount.text(held)) pris sur le serveur" }
        case (.disk, .on(let load)) where load.disk != nil, (.disk, .paused(let load)) where load.disk != nil:
            let used = load.disk ?? 0
            self.init(value: Amount.text(used), of: Usage(used: used, total: limits.disk))
        case (_, .off):
            self.init(value: metric.text(0), note: machine.stillness, share: 0)
        case (_, .paused):
            self.init(value: metric.text(0), note: "machine en pause", share: 0)
        // Only a container tells how full it is: a virtual machine shows how fast it goes, as the network does.
        case (_, .on):
            self.init(speed: metric, lastHour: lastHour, now: now)
        }
    }

    private init(value: String, of usage: Usage) {
        self.init(value: value, note: "sur \(Amount.text(usage.total))", share: usage.fraction)
    }

    /// A speed has no limit of its own: it is compared to the fastest minute of the last hour.
    init(speed metric: Metric, lastHour: [UsageSample], now: Date) {
        guard let latest = lastHour.last, now.timeIntervalSince(latest.date) < 300 else {
            self.init(value: "–", note: "aucune mesure récente", share: nil)
            return
        }
        let (main, other) = (metric.lines[0], metric.lines[1])
        let peak = lastHour.map(main.value).max() ?? 0
        self.init(
            value: metric.text(main.value(latest)), note: "\(main.participle), \(metric.text(other.value(latest))) \(other.participle)",
            share: peak > 0 ? main.value(latest) / peak : 0, reference: "Comparé au pic de la dernière heure\u{00A0}: \(metric.text(peak))"
        )
    }

    /// `6 cœurs`, `0,5 cœur`
    private static func cores(_ count: Double) -> String {
        "\(Amount.number(count))\u{00A0}\(count < 2 ? "cœur" : "cœurs")"
    }
}

nonisolated extension Machine {
    /// How it is, as far as its figures go.
    fileprivate enum Situation {
        /// The host does not answer.
        case unknown
        case off
        /// Nobody has measured it yet: a machine that is on never holds nothing.
        case starting
        case on(Load)
        case paused(Load)

        var load: Load? {
            switch self {
            case .on(let load), .paused(let load): load
            case .unknown, .off, .starting: nil
            }
        }

        var isStarting: Bool {
            if case .starting = self { true } else { false }
        }
    }

    fileprivate var situation: Situation {
        switch state {
        case .unknown: .unknown
        case .stopped, .template: .off
        case .running(let load), .paused(let load):
            if load.memory == 0 { .starting } else if case .paused = state { .paused(load) } else { .on(load) }
        }
    }

    /// Why nothing goes through it. A sleeping machine is off, with its memory on a disk.
    fileprivate var stillness: String {
        switch (state, lock) {
        case (.template, _): "ne s’allume jamais"
        case (_, "suspended"): "machine en veille"
        default: "machine éteinte"
        }
    }

    /// Why nothing was measured over a whole period.
    var silence: String {
        if load != nil { return "Aucune mesure pour l’instant" }
        return state == .template ? "Un modèle ne s’allume jamais" : "Éteinte pendant toute la période"
    }

    /// Whether its last measure is about the present, rather than about before it was paused, stopped or started again.
    var isMeasured: Bool {
        if case .on = situation { true } else { false }
    }
}

import Foundation
import ProxmoxKit

nonisolated extension Weekday {
    var name: String {
        switch self {
        case .monday: "lundi"
        case .tuesday: "mardi"
        case .wednesday: "mercredi"
        case .thursday: "jeudi"
        case .friday: "vendredi"
        case .saturday: "samedi"
        case .sunday: "dimanche"
        }
    }
}

nonisolated extension Rhythm {
    /// `Chaque jour à 02:30`, `Du lundi au vendredi à 02:30`, `Le 1er du mois à 02:30`
    var words: String {
        let when = switch days {
        case .week(let days) where days.count == 7: "Chaque jour"
        case .week(let days): Self.week(days.sorted { $0.rawValue < $1.rawValue })
        case .month(let days): "\(days.count == 1 ? "Le" : "Les") \(days.sorted().map { $0 == 1 ? "1er" : String($0) }.joined(separator: ", ")) du mois"
        }
        return "\(when) à \(time.text)"
    }

    private static func week(_ days: [Weekday]) -> String {
        if days == [.saturday, .sunday] { return "Le week-end" }
        guard let first = days.first, let last = days.last else { return "" }
        // Those that follow each other are said from one end to the other.
        if days.count > 2, last.rawValue - first.rawValue == days.count - 1 { return "Du \(first.name) au \(last.name)" }
        return "Chaque " + days.map(\.name).joined(separator: ", ")
    }
}

nonisolated extension Retention.Span {
    /// What is counted, one or several.
    func unit(_ count: Int) -> String {
        switch self {
        case .last: count == 1 ? "dernière" : "dernières"
        case .hourly: count == 1 ? "heure" : "heures"
        case .daily: count == 1 ? "jour" : "jours"
        case .weekly: count == 1 ? "semaine" : "semaines"
        case .monthly: "mois"
        case .yearly: count == 1 ? "an" : "ans"
        }
    }
}

nonisolated extension Retention {
    /// `7 jours, 4 semaines, 3 mois`
    var words: String {
        if keepsAll { return "Toutes gardées" }
        return Span.allCases.filter { self[$0] > 0 }.map { $0 == .last && self[$0] == 1 ? "la dernière" : "\(self[$0])\u{00A0}\($0.unit(self[$0]))" }.joined(separator: ", ")
    }

    /// What is left of a schedule after a year: how many for each machine, and since when.
    func outlook(of schedule: String, from now: Date) -> (count: Int, oldest: Date)? {
        guard let event = CalendarEvent(schedule), let year = Calendar.current.date(byAdding: .year, value: 1, to: now) else { return nil }
        let kept = course(then: event.dates(from: now, to: year, in: .current, limit: 9000), in: .current).kept
        return kept.last.map { (kept.count, $0) }
    }
}

extension BackupJob {
    /// `Chaque jour à 02:30`, or what Proxmox was told when no words say it.
    var rhythm: String { Rhythm(schedule)?.words ?? schedule }

    /// `Toutes les machines`, `Toutes sauf web`, `web, home-lab`
    func subjects(among machines: [Machine]) -> String {
        func names(_ ids: Set<Machine.ID>) -> String { ids.sorted().map { id in machines.first { $0.id == id }?.name ?? String(id) }.joined(separator: ", ") }
        return switch self.machines {
        case .all(let exceptions): exceptions.isEmpty ? "Toutes les machines" : "Toutes sauf \(names(exceptions))"
        case .only(let ids): names(ids)
        case .pool(let name): "Pool \(name)"
        }
    }

    var place: String {
        switch destination {
        case .storage(let name): name
        case .folder(let path): path
        }
    }
}

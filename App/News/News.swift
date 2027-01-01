import Foundation
import ProxmoxKit

/// Something that has just happened on a server, worth telling somebody who looks elsewhere.
nonisolated struct News: Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        /// A long task is over.
        case done
        case failure
        /// A machine or a server that stops by itself.
        case outage
    }

    let kind: Kind
    let title: String
    let detail: String
    /// Where it can be looked at.
    let place: Place
}

/// What is known of a server at one moment, to be compared with the next.
nonisolated struct Report: Sendable {
    let server: ServerSession.ID
    let name: String
    let nodes: [Node]
    let machines: [Machine]
    let tasks: [TaskRecord]
    /// For how long it has not answered.
    let silence: TimeInterval?
}

nonisolated extension News {
    /// Under that, somebody has hardly had the time to look elsewhere.
    static let longTask: TimeInterval = 15
    /// A network that hiccups is no news.
    static let longSilence: TimeInterval = 60

    static func between(_ old: Report, _ new: Report) -> [News] {
        guard old.server == new.server else { return [] }
        return tasks(from: old, to: new) + machines(from: old, to: new) + silence(from: old, to: new)
    }

    /// Those that were seen running, and are over.
    private static func tasks(from old: Report, to new: Report) -> [News] {
        let running = Set(old.tasks.filter(\.isRunning).map(\.id))
        return new.tasks.compactMap { task in
            guard running.contains(task.id), case .ended(let end, let outcome) = task.state, task.family != .consoles else { return nil }
            let subject = task.machine.flatMap { id in (new.machines + old.machines).first { $0.id == id }?.name } ?? new.name
            let place = Place(server: new.server, subject: .tasks)
            if let reason = outcome.failure { return News(kind: .failure, title: "\(task.title)\u{00A0}: échec", detail: "\(subject). \(reason)", place: place) }
            guard end.timeIntervalSince(task.startedAt) >= longTask else { return nil }
            return News(kind: .done, title: "\(task.title)\u{00A0}: terminé", detail: subject, place: task.machine.map { Place(server: new.server, subject: .machine($0)) } ?? place)
        }
    }

    /// Those that were on and are off, when nobody has asked for it. A host that starts again took its machines down with it, and wakes them itself.
    private static func machines(from old: Report, to new: Report) -> [News] {
        let restarted = Set(new.nodes.filter { node in old.nodes.contains { $0.id == node.id && ($0.load?.uptime ?? .zero) > (node.load?.uptime ?? .zero) } }.map(\.id))
        return new.machines.compactMap { machine in
            guard machine.state == .stopped, !restarted.contains(machine.node), machine.lock == nil, old.machines.contains(where: { $0.id == machine.id && $0.load != nil }) else { return nil }
            let isAsked = (new.tasks + old.tasks).contains { task in
                task.machine == machine.id && (task.family == .power || task.family == .backups || task.family == .snapshots) || task.machine == nil && task.kind.hasPrefix("stopall")
            }
            if isAsked { return nil }
            return News(kind: .outage, title: "\(machine.name) s’est arrêtée", detail: "Personne ne l’a demandé sur \(new.name)", place: Place(server: new.server, subject: .machine(machine.id)))
        }
    }

    private static func silence(from old: Report, to new: Report) -> [News] {
        let (wasLong, isLong) = ((old.silence ?? 0) >= longSilence, (new.silence ?? 0) >= longSilence)
        let place = Place(server: new.server, subject: .server)
        if isLong, !wasLong { return [News(kind: .outage, title: "\(new.name) ne répond plus", detail: "Depuis une minute", place: place)] }
        if wasLong, new.silence == nil { return [News(kind: .outage, title: "\(new.name) répond de nouveau", detail: "", place: place)] }
        return []
    }
}

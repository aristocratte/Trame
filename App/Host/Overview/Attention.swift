import Foundation
import ProxmoxKit

/// Something about the server that deserves a look, and where it is settled.
nonisolated struct Attention: Identifiable, Equatable {
    enum Subject: Hashable {
        case noBackupJob
        case fullStorage(Storage.ID)
        case promisedMemory(Node.ID)
        case failedTask(TaskID)
    }

    let subject: Subject
    let symbol: String
    let title: String
    let detail: String
    /// What the button says, and where it leads.
    let remedy: String
    let place: Place.Subject
    var tab: MachineTab?

    var id: Subject { subject }
}

nonisolated extension Attention {
    /// The gravest first. Nothing when all is well.
    ///
    /// - Parameter unplanned: machines that no scheduled backup takes, `nil` as long as nobody knows.
    static func all(in snapshot: ClusterSnapshot, tasks: [TaskRecord], unplanned: Set<Machine.ID>?, now: Date) -> [Attention] {
        storages(in: snapshot) + failures(in: tasks, of: snapshot, now: now) + memory(in: snapshot) + backups(in: snapshot, unplanned: unplanned)
    }

    private static func storages(in snapshot: ClusterSnapshot) -> [Attention] {
        snapshot.storages.compactMap { storage in
            guard let usage = storage.usage, usage.isTight else { return nil }
            return Attention(
                subject: .fullStorage(storage.id), symbol: "internaldrive", title: "\(storage.name) est plein à \(Amount.percent(usage.fraction))",
                detail: "\(Amount.text(usage.free)) libres", remedy: "Faire de la place", place: .storage(storage.id)
            )
        }
    }

    /// Those of the last day, unless the same thing has gone well since.
    private static func failures(in tasks: [TaskRecord], of snapshot: ClusterSnapshot, now: Date) -> [Attention] {
        var seen: Set<[String]> = []
        let latest = tasks.sorted { $0.startedAt > $1.startedAt }.filter { seen.insert([$0.kind, $0.subject ?? ""]).inserted }
        return latest.compactMap { task in
            // A console that is closed often ends as a failure, and nobody cares.
            guard let failure = task.failure, task.family != .consoles, now.timeIntervalSince(task.startedAt) < 86_400 else { return nil }
            let machine = task.machine.flatMap { id in snapshot.machines.first { $0.id == id } }
            return Attention(
                subject: .failedTask(task.id), symbol: task.symbol, title: [task.title, machine?.name].compactMap(\.self).joined(separator: "\u{00A0}: ") + " a échoué",
                detail: failure, remedy: "Voir", place: .tasks
            )
        }
    }

    /// A little more than there is does no harm: few machines ever take all they may.
    private static func memory(in snapshot: ClusterSnapshot) -> [Attention] {
        snapshot.nodes.compactMap { node in
            guard let total = node.load?.memory.total else { return nil }
            let machines = snapshot.machines.filter { $0.node == node.id && $0.load != nil }
            let promised = machines.reduce(0) { $0 + $1.limits.memory }
            guard Double(promised) > Double(total) * 1.1, let largest = machines.max(by: { $0.limits.memory < $1.limits.memory }) else { return nil }
            return Attention(
                subject: .promisedMemory(node.id), symbol: Metric.memory.symbol, title: "Les machines ont droit à \(Amount.text(promised)) de mémoire, \(node.id) en a \(Amount.text(total))",
                detail: "Si elles prennent tout, Linux en arrêtera une", remedy: "Régler \(largest.name)", place: .machine(largest.id), tab: .hardware
            )
        }
    }

    private static func backups(in snapshot: ClusterSnapshot, unplanned: Set<Machine.ID>?) -> [Attention] {
        let machines = snapshot.machines.filter { unplanned?.contains($0.id) == true && $0.state != .template }
        guard let first = machines.first else { return [] }
        return [Attention(
            subject: .noBackupJob, symbol: "calendar.badge.exclamationmark",
            title: machines.count == 1 ? "\(first.name) n’a pas de sauvegarde planifiée" : "\(machines.count) machines n’ont pas de sauvegarde planifiée",
            detail: machines.count == 1 ? first.reference : machines.map(\.name).joined(separator: ", "), remedy: "Planifier", place: .host(.backups)
        )]
    }
}

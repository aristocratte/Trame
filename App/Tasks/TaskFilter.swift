import ProxmoxKit

/// Which tasks to show.
nonisolated struct TaskFilter: Hashable {
    /// `nil`: all of them.
    var family: TaskFamily?
    var onlyFailures = false

    func accepts(_ task: TaskRecord) -> Bool {
        (family == nil || task.family == family) && (!onlyFailures || task.failure != nil)
    }
}

nonisolated extension [TaskRecord] {
    /// Newest first, each one once. What was read last says how it goes.
    func updated(with recent: [TaskRecord]) -> [TaskRecord] {
        let fresh = Set(recent.map(\.id))
        return (recent + filter { !fresh.contains($0.id) }).sorted { ($0.startedAt, $0.id.rawValue) > ($1.startedAt, $1.id.rawValue) }
    }
}

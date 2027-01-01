import ProxmoxKit

/// A line of the list: one task, or the same one done again and again without a problem.
nonisolated struct TaskStretch: Hashable, Identifiable {
    let latest: TaskRecord
    /// Newest first. Empty for a task on its own.
    let earlier: [TaskRecord]

    /// The oldest one, since the next one will come before the others.
    var id: TaskID { (earlier.last ?? latest).id }
    var tasks: [TaskRecord] { [latest] + earlier }

    /// - Parameter tasks: newest first.
    static func folding(_ tasks: [TaskRecord]) -> [TaskStretch] {
        var runs: [[TaskRecord]] = []
        for task in tasks {
            if let last = runs.last?.last, task.repeats(last) { runs[runs.count - 1].append(task) } else { runs.append([task]) }
        }
        return runs.flatMap { run in
            // Two in a row are still worth a line each.
            run.count > 2 ? [TaskStretch(latest: run[0], earlier: Array(run.dropFirst()))] : run.map { TaskStretch(latest: $0, earlier: []) }
        }
    }
}

nonisolated extension TaskRecord {
    fileprivate func repeats(_ other: TaskRecord) -> Bool {
        guard !isRunning, !other.isRunning, failure == nil, other.failure == nil else { return false }
        return (kind, subject, user) == (other.kind, other.subject, other.user)
    }
}

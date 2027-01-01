import ProxmoxKit

/// The tasks of the copy, those that run and those that are over, whichever part of it has started them.
///
/// Nothing runs anywhere: a task is a time to wait, lines that come meanwhile, and what is different at the end.
actor TaskBook {
    private var journal: TaskJournal
    private var running: [TaskID: Task<Void, Never>] = [:]
    /// Tasks last what they are said to, times this. With `0`, they are over as soon as they have started.
    let pace: Double

    init(pace: Double, journal: TaskJournal = .recorded) {
        (self.pace, self.journal) = (pace, journal)
    }

    /// Newest first.
    var records: [TaskRecord] { journal.records }

    func log(of task: TaskID) throws(ProxmoxError) -> [String] { try journal.log(of: task) }

    /// - Parameters:
    ///   - kind: as Proxmox calls it: `vzstart`, `aptupdate`.
    ///   - subject: a machine, a service, a file… Empty when it is about the host itself. It has neither blanks nor colons.
    ///   - log: without its last line, which says how the task ended.
    ///   - prefix: what comes before the reason when it fails: `download failed: `.
    ///   - finish: runs when the time is up. What it throws is how the task fails.
    ///   - undo: runs instead when the task is interrupted.
    func start(
        _ kind: String, about subject: String, lasting seconds: Double, writing log: [String], failingWith prefix: String = "",
        finish: @escaping @Sendable () async throws(ProxmoxError) -> Void, undo: @escaping @Sendable () async -> Void = {}
    ) throws(ProxmoxError) -> TaskID {
        let duration = seconds * pace
        let task = try journal.open(kind, about: subject, lasting: duration, writing: log)
        running[task] = Task {
            if (try? await Task.sleep(for: .seconds(duration))) == nil {
                await undo()
                journal.interrupt(task, .failed("\(prefix)received interrupt"))
            } else {
                do throws(ProxmoxError) {
                    try await finish()
                    journal.close(task, .succeeded)
                } catch {
                    journal.close(task, .failed(prefix + error.explanation))
                }
            }
            running[task] = nil
        }
        return task
    }

    /// Returns once the task is over.
    func outcome(of task: TaskID) async throws(ProxmoxError) -> TaskOutcome {
        await running[task]?.value
        if Task.isCancelled { throw .cancelled }
        guard case .ended(_, let outcome) = journal[task]?.state else { throw .rejected("no such task '\(task.rawValue)'") }
        return outcome
    }

    /// Ends a task before its time, and returns once it has ended. One that is over stays as it is.
    func interrupt(_ task: TaskID) async throws(ProxmoxError) {
        if journal[task] == nil { throw .invalid("upid", "no such task") }
        running[task]?.cancel()
        await running[task]?.value
    }
}

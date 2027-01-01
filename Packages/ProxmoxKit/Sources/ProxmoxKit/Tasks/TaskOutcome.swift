public enum TaskOutcome: Hashable, Sendable {
    case succeeded
    /// Carries Proxmox's exit message.
    case failed(String)
    /// Its log stops without a word about how it went: the host went off, or the job was killed.
    case cutShort

    /// `OK`, `WARNINGS: 2`, or what went wrong.
    init(exitStatus: String) {
        self = switch exitStatus {
        case "OK": .succeeded
        case _ where exitStatus.hasPrefix("WARNINGS"): .succeeded
        case "unexpected status", "unable to read tail (got 0 bytes)": .cutShort
        default: .failed(exitStatus)
        }
    }
}

extension ProxmoxClient {
    /// Returns once the job has ended.
    public func outcome(of task: TaskID) async throws(ProxmoxError) -> TaskOutcome {
        var pause = Duration.milliseconds(300)
        var failuresInARow = 0
        while true {
            do {
                let report = try await api.call(.get, ["nodes", task.node, "tasks", task.rawValue, "status"])
                if try report["status"].decode() == "stopped" {
                    return TaskOutcome(exitStatus: try report["exitstatus"].decode())
                }
                failuresInARow = 0
            } catch {
                // The job goes on without us, so a network that hiccups says nothing about it.
                failuresInARow += 1
                guard case .unreachable = error, failuresInARow <= 3 else { throw error }
            }
            do { try await Task.sleep(for: pause) } catch { throw .cancelled }
            pause = min(pause * 1.5, .milliseconds(1500))
        }
    }

    /// Ends a job before it is over, and returns once it has cleaned up behind it. Its outcome is then a failure.
    public func interrupt(_ task: TaskID) async throws(ProxmoxError) {
        try await api.call(.delete, ["nodes", task.node, "tasks", task.rawValue])
    }
}

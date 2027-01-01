import Foundation

/// A job in a server's activity log.
public struct TaskRecord: Hashable, Sendable, Identifiable {
    public let id: TaskID
    /// Raw Proxmox type: `vzstart`, `qmigrate`, `vzdump`…
    public let kind: String
    /// What the job is about, usually a machine's number. `nil` when it is about the host itself.
    public let subject: String?
    /// `root@pam`
    public let user: String
    public let startedAt: Date
    public let state: State

    public enum State: Hashable, Sendable {
        case running
        case ended(at: Date, TaskOutcome)
    }

    public init(id: TaskID, kind: String, subject: String?, user: String, startedAt: Date, state: State) {
        self.id = id
        self.kind = kind
        self.subject = subject
        self.user = user
        self.startedAt = startedAt
        self.state = state
    }
}

extension ProxmoxClient {
    /// Everything done to one machine that the node still remembers, newest first.
    ///
    /// An account without the Sys.Audit privilege on the node only sees what it did itself.
    public func tasks(of machine: Machine) async throws(ProxmoxError) -> [TaskRecord] {
        // Unless told otherwise, Proxmox stops after 50 and leaves out what is still running.
        try await tasks(at: ["nodes", machine.node, "tasks"], ["vmid": String(machine.id), "source": "all", "limit": "1000"])
    }

    /// Newest first.
    public func recentTasks() async throws(ProxmoxError) -> [TaskRecord] {
        try await tasks(at: ["cluster", "tasks"])
    }

    func tasks(at path: [String], _ parameters: Parameters = [:]) async throws(ProxmoxError) -> [TaskRecord] {
        try await api.call(.get, path, parameters).elements().map(TaskRecord.init(entry:)).sorted {
            // Jobs started together share their second. The identifier keeps their order from changing.
            ($0.startedAt, $0.id.rawValue) > ($1.startedAt, $1.id.rawValue)
        }
    }
}

extension TaskRecord {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        self.init(
            id: try TaskID(parsing: try entry["upid"].decode()),
            kind: try entry["type"].decode(),
            subject: try entry["id"].decodeIfPresent(),
            user: try entry["user"].decode(),
            startedAt: try entry["starttime"].decode(),
            state: try State(entry: entry)
        )
    }
}

extension TaskRecord.State {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        guard let end: Date = try entry["endtime"].decodeIfPresent() else {
            self = .running
            return
        }
        self = .ended(at: end, TaskOutcome(exitStatus: try entry["status"].decode()))
    }
}

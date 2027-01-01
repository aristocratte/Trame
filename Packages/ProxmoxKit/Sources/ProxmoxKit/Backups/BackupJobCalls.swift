import Foundation

extension ProxmoxClient {
    /// In the order they were made.
    public func backupJobs() async throws(ProxmoxError) -> [BackupJob] {
        try await api.call(.get, ["cluster", "backup"]).elements().map(BackupJob.init(entry:))
    }

    public func add(_ job: BackupJob) async throws(ProxmoxError) {
        try await api.call(.post, ["cluster", "backup"], job.creation)
    }

    /// Only sends what differs.
    public func change(_ job: BackupJob, to new: BackupJob) async throws(ProxmoxError) {
        let change = new.change(from: job)
        if !change.isEmpty { try await api.call(.put, ["cluster", "backup", job.id], change) }
    }

    /// The backups it has made stay.
    public func remove(_ job: BackupJob) async throws(ProxmoxError) {
        try await api.call(.delete, ["cluster", "backup", job.id])
    }

    /// Runs it now on one host, whether it is on or not. `nil` when it has nothing to take there.
    public func run(_ job: BackupJob, on node: Node.ID) async throws(ProxmoxError) -> TaskID? {
        let answer: String = try await api.call(.post, ["nodes", node, "vzdump"], job.run).decode()
        return answer == "OK" ? nil : try TaskID(parsing: answer)
    }

    /// When a schedule comes round, as the server reckons it, from now on. Throws what is wrong with it.
    public func dates(of schedule: String, count: Int) async throws(ProxmoxError) -> [Date] {
        try await api.call(.get, ["cluster", "jobs", "schedule-analyze"], ["schedule": schedule, "iterations": String(count)]).elements()
            .map { entry throws(ProxmoxError) in try entry["timestamp"].decode() }
    }

    /// How many backups are kept on a storage when a job does not say.
    public func usualRetention(on storage: Storage) async throws(ProxmoxError) -> Retention {
        let defaults = try await api.call(.get, ["nodes", storage.node, "vzdump", "defaults"], ["storage": storage.name])
        return Retention(Fields(try defaults["prune-backups"].decodeIfPresent() ?? ""))
    }

    /// The backups made on a host lately, by a job or by hand, newest first.
    public func backupTasks(on node: Node.ID) async throws(ProxmoxError) -> [TaskRecord] {
        try await tasks(at: ["nodes", node, "tasks"], ["typefilter": "vzdump", "source": "all", "limit": "100"])
    }

    /// The storages that are a Proxmox Backup Server, by name.
    public func backupServers() async throws(ProxmoxError) -> Set<String> {
        Set(try await api.call(.get, ["storage"], ["type": "pbs"]).elements().map { entry throws(ProxmoxError) in try entry["storage"].decode() as String })
    }
}

extension BackupJob {
    init(entry: Payload) throws(ProxmoxError) {
        var options: [String: String] = [:]
        var paths: [String] = []
        for (option, payload) in entry.fields where !payload.isAbsent {
            switch payload.value {
            case .array(let items) where option == "exclude-path": paths = items.compactMap { String(loose: $0) }
            // `{"keep-last":"3"}` for `keep-last=3`.
            case .object: options[option] = payload.fields.compactMap { name, field in String(loose: field.value).map { "\(name)=\($0)" } }.joined(separator: ",")
            case .bool(let flag): options[option] = flag ? "1" : "0"
            default: options[option] = String(loose: payload.value)
            }
        }
        self.init(id: try entry["id"].decode(), options: options, paths: paths)
        nextRun = try entry["next-run"].decodeIfPresent()
    }
}

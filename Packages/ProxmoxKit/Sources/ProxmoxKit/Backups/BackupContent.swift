/// What a job takes of a machine.
public struct BackupContent: Hashable, Sendable, Identifiable {
    /// Of the machine.
    public let id: Machine.ID
    /// Deleted without having been taken out of the job, which fails for it each time.
    public let isGone: Bool
    public let disks: [Disk]

    public struct Disk: Hashable, Sendable, Identifiable {
        /// `scsi0`, `mp1`
        public let id: String
        /// `local-lvm:vm-110-disk-1`, or a folder of the host.
        public let volume: String
        public let isTaken: Bool

        public init(id: String, volume: String, isTaken: Bool) {
            self.id = id
            self.volume = volume
            self.isTaken = isTaken
        }
    }

    public init(id: Machine.ID, isGone: Bool, disks: [Disk]) {
        self.id = id
        self.isGone = isGone
        self.disks = disks
    }
}

extension ProxmoxClient {
    /// Machine by machine, by number.
    public func contents(of job: BackupJob) async throws(ProxmoxError) -> [BackupContent] {
        try await api.call(.get, ["cluster", "backup", job.id, "included_volumes"])["children"].elements().map(BackupContent.init(entry:)).sorted { $0.id < $1.id }
    }
}

extension BackupContent {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        var disks: [Disk] = []
        // A machine without any has no list either.
        for disk in entry["children"].isAbsent ? [] : try entry["children"].elements() {
            // `110:scsi0`
            let id: String = try disk["id"].decode()
            disks.append(Disk(
                id: id.split(separator: ":").last.map(String.init) ?? id, volume: try disk["name"].decodeIfPresent() ?? "", isTaken: try disk["included"].decodeIfPresent() ?? false
            ))
        }
        self.init(id: try entry["id"].decode(), isGone: try entry["type"].decode() == "unknown", disks: disks)
    }
}

import Foundation

/// Backups the server makes by itself, when their time comes.
public struct BackupJob: Hashable, Sendable, Identifiable {
    /// `backup-5e1f0c2a-77b1`
    public let id: String
    public var isOn = true
    public var comment = ""

    public var machines: Selection
    /// Only those of this host. `nil`: wherever they are.
    public var node: Node.ID?
    public var destination: Destination

    /// `mon..fri 02:30`: a `CalendarEvent`, and often a `Rhythm`.
    public var schedule: String
    /// If the server was off when its time came, it runs as soon as the server is back.
    public var catchesUp = false
    /// When the job was read. `nil` for one that never comes round again.
    public var nextRun: Date?

    /// `nil`: what the storage says.
    public var retention: Retention?
    public var mode = BackupOptions.Mode.snapshot
    public var compression = BackupOptions.Compression.zstd
    /// With the variables of Proxmox, `{{guestname}}`, and on as many lines as it takes.
    public var notes = ""
    /// Proxmox then never deletes what the job makes, whatever its retention.
    public var isProtected = false

    /// Files and folders left out of the backups of containers: `/var/cache/*`
    public var skippedPaths: [String] = []
    /// `/tmp`, `/var/tmp` and the like.
    public var skipsTemporaryFiles = true

    public var notice = Notice.automatic
    /// Mail addresses or accounts, for the notices sent by mail.
    public var recipients = ""
    public var tellsFailuresOnly = false

    /// A program of the host, run at each step.
    public var script = ""
    public var temporaryFolder = ""
    public var effort = Effort()

    /// The options nothing here knows, as Proxmox writes them.
    let others: [String: String]

    public enum Selection: Hashable, Sendable {
        /// Those to come too.
        case all(except: Set<Machine.ID>)
        case only(Set<Machine.ID>)
        /// Whatever is in it when the time comes.
        case pool(String)
    }

    public enum Destination: Hashable, Sendable {
        case storage(String)
        /// Of the host. Only root can ask for one.
        case folder(String)
    }

    /// How somebody is told of the result.
    public enum Notice: String, Hashable, Sendable {
        /// By mail when there are recipients, by the notifications of the server otherwise.
        case automatic = "auto"
        case notifications = "notification-system"
        case mail = "legacy-sendmail"
        case nobody = "none"
    }

    /// How hard it works, and how long it waits. `nil`: what the host is set to.
    public struct Effort: Hashable, Sendable {
        /// KiB per second. 0 for no limit.
        public var bandwidth: Int?
        /// From 0, before everything else, to 7. 8 only works when the disk is idle.
        public var diskPriority: Int?
        /// For Zstandard. 0 takes half of the cores.
        public var zstdThreads: Int?
        /// For gzip, done by pigz when there is a number. 1 takes half of the cores.
        public var gzipThreads: Int?
        /// Reads at a time, for a virtual machine.
        public var workers: Int?
        /// Files known at a time, for a container that goes to a Proxmox Backup Server.
        public var filesInMemory: Int?
        /// The storage that takes in what a virtual machine writes meanwhile, so that it does not wait for the backup.
        public var writeCache: String?
        /// How a Proxmox Backup Server finds what has changed in a container: `data`, `metadata`.
        public var changeDetection = ""
        /// Minutes, for another backup to end.
        public var patience: Int?
        /// Minutes, for a machine to turn off.
        public var stopDelay: Int?
    }

    /// - Parameter id: letters, digits, hyphens and underscores.
    public init(id: String = Self.newID(), machines: Selection, destination: Destination, schedule: String) {
        (self.id, self.machines, self.destination, self.schedule, others) = (id, machines, destination, schedule, [:])
    }

    /// Like those made in the web interface: `backup-5e1f0c2a-77b1`
    public static func newID() -> String { "backup-\(UUID().uuidString.lowercased().prefix(13))" }

    /// The same settings under another identifier.
    public func copy() -> BackupJob { BackupJob(id: Self.newID(), options: options, paths: skippedPaths) }
}

extension BackupJob {
    /// Whether it takes a machine when its time comes, as long as it is on.
    public func takes(_ machine: Machine, from pools: [ResourcePool] = []) -> Bool {
        if let node, node != machine.node { return false }
        return switch machines {
        case .all(let exceptions): !exceptions.contains(machine.id)
        case .only(let machines): machines.contains(machine.id)
        case .pool(let name): pools.first { $0.id == name }?.machines.contains(machine.id) ?? false
        }
    }
}


/// Where what a backup holds goes.
public enum RestoreTarget: Hashable, Sendable {
    /// Over the machine, which has to be off: everything since then is lost.
    ///
    /// A container loses all its volumes: those the backup left out come back empty.
    case sameMachine
    /// Beside the machine, which is left alone, under a number nobody has.
    ///
    /// Two machines with the same hardware addresses cannot be on a network together.
    case newMachine(Machine.ID, keepsAddresses: Bool)
}

/// What a machine made of a backup has that the backup does not say. What is `nil` is as it was.
public struct RestoreChanges: Hashable, Sendable {
    /// For all its disks.
    public var storage: String?
    public var name: String?
    public var cores: Int?
    /// Virtual machines only.
    public var sockets: Int?
    /// In bytes.
    public var memory: Int64?
    /// Containers only.
    public var isUnprivileged: Bool?
    /// The pool a new machine is put in.
    public var pool: ResourcePool.ID?
    /// In KiB a second. `nil`: what the server allows.
    public var bandwidth: Int?
    /// It starts at once, and reads what it misses as it goes. A virtual machine on a Proxmox Backup Server only.
    public var startsMeanwhile = false

    public init() {}

    public var isEmpty: Bool { self == RestoreChanges() }
}

/// How long a machine has to stop by itself, and what happens when it has not.
public struct ShutdownTerms: Hashable, Sendable {
    /// In seconds. `nil`: a minute, unless the startup order of a virtual machine says otherwise.
    public var delay: Int?
    /// Otherwise it stays on, and the job fails.
    public var cutsPower: Bool

    public init(delay: Int? = nil, cutsPower: Bool = false) {
        self.delay = delay
        self.cutsPower = cutsPower
    }
}

public struct BackupOptions: Hashable, Sendable {
    /// The name of the storage it goes to.
    public var storage: String
    public var mode: Mode
    public var compression: Compression
    public var notes: String
    /// Proxmox then refuses to delete it.
    public var isProtected: Bool

    public enum Mode: String, Hashable, Sendable, CaseIterable {
        /// The machine keeps running.
        case snapshot
        /// Paused for a moment.
        case suspend
        /// Off for the whole copy.
        case stop
    }

    public enum Compression: String, Hashable, Sendable, CaseIterable {
        case zstd, lzo, gzip
        case none = "0"
    }

    public init(storage: String, mode: Mode = .snapshot, compression: Compression = .zstd, notes: String = "", isProtected: Bool = false) {
        self.storage = storage
        self.mode = mode
        self.compression = compression
        self.notes = notes
        self.isProtected = isProtected
    }
}

public struct CloneOptions: Hashable, Sendable {
    public var id: Machine.ID
    public var name: String
    /// Copies the disks. Otherwise the clone of a template only keeps what differs from it.
    public var isFull: Bool
    /// The name of the storage for the copy. `nil`: the same as the original.
    public var storage: String?
    /// Starts from a snapshot instead of the present.
    public var snapshot: Snapshot.ID?
    /// Another host. Only when both can reach the disks, where they are and where they go.
    public var node: Node.ID?
    /// What the disks of a virtual machine are written in. `nil`: as they were, when the storage can.
    public var format: DiskFormat?
    public var pool: ResourcePool.ID?
    /// In KiB a second. `nil`: what the server allows.
    public var bandwidth: Int?

    public init(id: Machine.ID, name: String, isFull: Bool = true, storage: String? = nil, snapshot: Snapshot.ID? = nil) {
        self.id = id
        self.name = name
        self.isFull = isFull
        self.storage = storage
        self.snapshot = snapshot
    }
}

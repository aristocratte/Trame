import Foundation

/// A virtual machine or a container.
public struct Machine: Hashable, Sendable, Identifiable {
    /// The Proxmox VMID, unique across a cluster.
    public let id: Int
    public let node: Node.ID
    public let kind: Kind
    public let name: String
    public let state: State
    public let limits: Limits
    public let tags: [String]
    /// Set while Proxmox holds the machine for a job: `backup`, `migrate`, `snapshot`…
    public let lock: String?

    public enum Kind: String, Hashable, Sendable {
        case virtualMachine = "qemu"
        case container = "lxc"
    }

    public enum State: Hashable, Sendable {
        case running(Load)
        /// Frozen where it was, still holding its memory. Virtual machines only.
        case paused(Load)
        case stopped
        case template
        /// The host does not answer, so nobody knows.
        case unknown
    }

    /// What the machine is allowed to take.
    public struct Limits: Hashable, Sendable {
        public let cores: Double
        public let memory: Int64
        public let disk: Int64

        public init(cores: Double, memory: Int64, disk: Int64) {
            self.cores = cores
            self.memory = memory
            self.disk = disk
        }
    }

    /// What it takes right now. Exists only while it is on.
    public struct Load: Hashable, Sendable {
        /// Share of its own cores in use, 0 to 1.
        public let processor: Double
        public let memory: Int64
        /// Memory held on the host. Proxmox reports it from version 9; before that it equals `memory`.
        public let memoryOnHost: Int64
        /// `nil` for virtual machines, which do not report it.
        public let disk: Int64?
        public let uptime: Duration
        /// Bytes since the machine started.
        public let received: Int64
        public let sent: Int64

        public init(processor: Double, memory: Int64, memoryOnHost: Int64, disk: Int64?, uptime: Duration, received: Int64, sent: Int64) {
            self.processor = processor
            self.memory = memory
            self.memoryOnHost = memoryOnHost
            self.disk = disk
            self.uptime = uptime
            self.received = received
            self.sent = sent
        }
    }

    public init(id: Int, node: Node.ID, kind: Kind, name: String, state: State, limits: Limits, tags: [String], lock: String?) {
        self.id = id
        self.node = node
        self.kind = kind
        self.name = name
        self.state = state
        self.limits = limits
        self.tags = tags
        self.lock = lock
    }

    public var load: Load? {
        switch state {
        case .running(let load), .paused(let load): load
        case .stopped, .template, .unknown: nil
        }
    }
}

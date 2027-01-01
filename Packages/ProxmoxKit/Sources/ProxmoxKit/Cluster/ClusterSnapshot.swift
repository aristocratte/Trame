import Foundation

/// Everything `GET /cluster/resources` says about a server at one moment.
public struct ClusterSnapshot: Hashable, Sendable {
    /// Sorted by name.
    public let nodes: [Node]
    /// Sorted by id. Templates are included.
    public let machines: [Machine]
    /// Sorted by name.
    public let storages: [Storage]

    public init(nodes: [Node], machines: [Machine], storages: [Storage]) {
        self.nodes = nodes
        self.machines = machines
        self.storages = storages
    }
}

/// An amount in use out of a total, in bytes.
public struct Usage: Hashable, Sendable {
    public let used: Int64
    public let total: Int64

    public init(used: Int64, total: Int64) {
        self.used = used
        self.total = total
    }

    public var free: Int64 { max(0, total - used) }
    public var fraction: Double { total > 0 ? min(1, max(0, Double(used) / Double(total))) : 0 }
}

/// A physical Proxmox host.
public struct Node: Hashable, Sendable, Identifiable {
    public let id: String
    public let state: State

    public enum State: Hashable, Sendable {
        case offline
        case online(Load)
    }

    public struct Load: Hashable, Sendable {
        /// Share of all cores in use, 0 to 1.
        public let processor: Double
        public let cores: Int
        public let memory: Usage
        /// The disk Proxmox itself is installed on.
        public let systemDisk: Usage
        public let uptime: Duration

        public init(processor: Double, cores: Int, memory: Usage, systemDisk: Usage, uptime: Duration) {
            self.processor = processor
            self.cores = cores
            self.memory = memory
            self.systemDisk = systemDisk
            self.uptime = uptime
        }
    }

    public init(id: String, state: State) {
        self.id = id
        self.state = state
    }
}

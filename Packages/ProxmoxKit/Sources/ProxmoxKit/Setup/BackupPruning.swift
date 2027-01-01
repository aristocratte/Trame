import Foundation

/// A backup, and what becomes of it when only some are kept.
public struct PruningVerdict: Hashable, Sendable, Identifiable {
    public let volume: Volume.ID
    public let machine: Machine.ID?
    public let createdAt: Date?
    public let fate: Fate

    public var id: Volume.ID { volume }

    public enum Fate: String, Hashable, Sendable {
        case keep, remove, protected
        /// Its name does not say what it is: Proxmox leaves it alone.
        case renamed
    }

    public init(volume: Volume.ID, machine: Machine.ID?, createdAt: Date?, fate: Fate) { (self.volume, self.machine, self.createdAt, self.fate) = (volume, machine, createdAt, fate) }
}

extension ProxmoxClient {
    /// What would go, without touching anything.
    public func pruning(of storage: Storage, keeping retention: Retention) async throws(ProxmoxError) -> [PruningVerdict] {
        try await api.call(.get, storage.pruning, ["prune-backups": retention.text]).elements().map { entry throws(ProxmoxError) in
            PruningVerdict(
                volume: try entry["volid"].decode(), machine: try entry["vmid"].decodeIfPresent(), createdAt: try entry["ctime"].decodeIfPresent(),
                fate: PruningVerdict.Fate(rawValue: try entry["mark"].decode()) ?? .renamed
            )
        }
    }

    /// Deletes for good those that are not kept.
    public func prune(_ storage: Storage, keeping retention: Retention) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.delete, storage.pruning, ["prune-backups": retention.text]).decode())
    }
}

extension Storage {
    fileprivate var pruning: [String] { ["nodes", node, "storage", name, "prunebackups"] }
}

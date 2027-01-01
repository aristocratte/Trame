import Foundation

/// A disk or a file on a storage.
public struct Volume: Hashable, Sendable, Identifiable {
    /// `local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst`
    public let id: String
    public let kind: Kind
    public let size: Int64
    public let createdAt: Date?
    /// The machine it belongs to, or was copied from.
    public let machine: Machine.ID?
    /// Their first line: Proxmox keeps the others for `notes(on:of:)`.
    public let notes: String?
    /// Proxmox refuses to delete it.
    public let isProtected: Bool

    public enum Kind: Hashable, Sendable {
        case backup
        case virtualMachineDisk
        case containerDisk
        case installer
        case containerTemplate
        case snippet
        /// Whatever a later version of Proxmox adds, by its raw name.
        case other(String)

        public init(content: String) {
            self = switch content {
            case "backup": .backup
            case "images": .virtualMachineDisk
            case "rootdir": .containerDisk
            case "iso": .installer
            case "vztmpl": .containerTemplate
            case "snippets": .snippet
            default: .other(content)
            }
        }
    }

    public init(id: String, kind: Kind, size: Int64, createdAt: Date?, machine: Machine.ID?, notes: String?, isProtected: Bool) {
        self.id = id
        self.kind = kind
        self.size = size
        self.createdAt = createdAt
        self.machine = machine
        self.notes = notes
        self.isProtected = isProtected
    }

    /// Without the storage and the folder: `vzdump-lxc-109-2026_10_27-02_41_00.tar.zst`
    public var name: String {
        String(id.split(separator: ":", maxSplits: 1).last?.split(separator: "/").last ?? "")
    }
}

extension ProxmoxClient {
    /// Newest first.
    public func volumes(on storage: Storage) async throws(ProxmoxError) -> [Volume] {
        var volumes: [Volume] = []
        for entry in try await api.call(.get, storage.path).elements() {
            volumes.append(Volume(
                id: try entry["volid"].decode(),
                kind: Volume.Kind(content: try entry["content"].decode()),
                size: try entry["size"].decodeIfPresent() ?? 0,
                createdAt: try entry["ctime"].decodeIfPresent(),
                machine: try entry["vmid"].decodeIfPresent(),
                notes: try entry["notes"].decodeIfPresent(),
                isProtected: try entry["protected"].decodeIfPresent() ?? false
            ))
        }
        return volumes.sorted { ($0.createdAt ?? .distantPast, $0.id) > ($1.createdAt ?? .distantPast, $1.id) }
    }

    /// The notes of a backup, whole. To be read before they are written again.
    public func notes(on volume: Volume.ID, of storage: Storage) async throws(ProxmoxError) -> String {
        try await api.call(.get, storage.path(of: volume))["notes"].decodeIfPresent() ?? ""
    }

    /// Only a backup has notes and can be protected.
    public func write(notes: String, on volume: Volume.ID, of storage: Storage) async throws(ProxmoxError) {
        try await api.call(.put, storage.path(of: volume), ["notes": notes])
    }

    public func protect(_ volume: Volume.ID, _ isProtected: Bool, on storage: Storage) async throws(ProxmoxError) {
        try await api.call(.put, storage.path(of: volume), ["protected": isProtected ? "1" : "0"])
    }

    /// How the machine was set up when it was backed up, as written in its configuration file.
    public func configuration(in backup: Volume.ID, on node: Node.ID) async throws(ProxmoxError) -> String {
        try await api.call(.get, ["nodes", node, "vzdump", "extractconfig"], ["volume": backup]).decode()
    }

    public func delete(_ volume: Volume.ID, from storage: Storage) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.delete, storage.path(of: volume)).decode())
    }
}

extension Storage {
    /// `/nodes/pve/storage/local/content`
    fileprivate var path: [String] { ["nodes", node, "storage", name, "content"] }

    fileprivate func path(of volume: Volume.ID) -> [String] { path + [volume] }
}

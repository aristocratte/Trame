/// Something made of the disks of a host, that a storage can be put on.
public struct DiskPool: Hashable, Sendable, Identifiable {
    /// `pve`, `data`, `tank`, `/mnt/pve/films`
    public let name: String
    public let kind: Kind
    /// `nil` for a folder: its storage says it.
    public let usage: Usage?
    /// The disks and partitions under it, when Proxmox says which.
    public let members: [String]
    /// Of a ZFS pool: `ONLINE`, `DEGRADED`, `FAULTED`.
    public let state: String?

    public var id: String { "\(kind) \(name)" }

    public enum Kind: Hashable, Sendable {
        case lvm
        /// In a group of LVM.
        case thin(group: String)
        case zfs
        case folder
    }

    public init(name: String, kind: Kind, usage: Usage?, members: [String] = [], state: String? = nil) {
        (self.name, self.kind, self.usage, self.members, self.state) = (name, kind, usage, members, state)
    }
}

/// What to make of some free disks.
public struct DiskPlan: Hashable, Sendable {
    public var name = ""
    public var shape = Shape.zfs
    /// Several for ZFS, one otherwise.
    public var disks: [HostDisk.ID] = []
    public var redundancy = Redundancy.single
    /// Of a folder.
    public var fileSystem = FileSystem.ext4
    /// Of ZFS: `on` lets it choose, which is LZ4.
    public var compression = "on"
    /// Of ZFS: 12 for sectors of 4 KiB, which nearly every disk has.
    public var sectorSize = 12
    /// Machines can use it at once.
    public var addsStorage = true

    public enum Shape: String, CaseIterable, Hashable, Sendable {
        case zfs, directory, lvmthin, lvm
    }

    public enum FileSystem: String, CaseIterable, Hashable, Sendable { case ext4, xfs }

    public enum Redundancy: String, CaseIterable, Hashable, Sendable {
        case single, mirror, raid10, raidz, raidz2, raidz3

        /// Under that, ZFS refuses.
        public var fewestDisks: Int {
            switch self {
            case .single: 1
            case .mirror: 2
            case .raid10: 4
            case .raidz: 3
            case .raidz2: 4
            case .raidz3: 5
            }
        }
    }

    public init() {}
}

extension ProxmoxClient {
    public func diskPools(of node: Node.ID) async throws(ProxmoxError) -> [DiskPool] {
        let root = ["nodes", node, "disks"]
        var pools: [DiskPool] = []
        let groups = try await api.call(.get, root + ["lvm"])["children"]
        if !groups.isAbsent {
            for group in try groups.elements() {
                let (size, free): (Int64, Int64) = (try group["size"].decode(), try group["free"].decode())
                pools.append(DiskPool(
                    name: try group["name"].decode(), kind: .lvm, usage: Usage(used: size - free, total: size),
                    members: try group["children"].elements().map { member throws(ProxmoxError) in try member["name"].decode() }
                ))
            }
        }
        for pool in try await api.call(.get, root + ["lvmthin"]).elements() {
            pools.append(DiskPool(name: try pool["lv"].decode(), kind: .thin(group: try pool["vg"].decode()), usage: Usage(used: try pool["used"].decode(), total: try pool["lv_size"].decode())))
        }
        // A host without ZFS refuses to talk about it.
        for pool in (try? await api.call(.get, root + ["zfs"]).elements()) ?? [] {
            let name: String = try pool["name"].decode()
            let details = try? await api.call(.get, root + ["zfs", name])
            pools.append(DiskPool(
                name: name, kind: .zfs, usage: Usage(used: try pool["alloc"].decode(), total: try pool["size"].decode()),
                members: details.map(Self.leaves) ?? [], state: try pool["health"].decodeIfPresent()
            ))
        }
        for folder in try await api.call(.get, root + ["directory"]).elements() {
            pools.append(DiskPool(name: try folder["path"].decode(), kind: .folder, usage: nil, members: [try folder["device"].decode()]))
        }
        return pools
    }

    /// The disks at the ends of the tree of a pool.
    private static func leaves(of tree: Payload) -> [String] {
        guard let children = try? tree["children"].elements(), !children.isEmpty else { return (try? tree["name"].decode()).map { [$0] } ?? [] }
        return children.flatMap(leaves)
    }

    /// All that is on the disks is lost.
    public func make(_ plan: DiskPlan, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        var parameters: Parameters = ["name": plan.name, "add_storage": plan.addsStorage ? "1" : "0"]
        switch plan.shape {
        case .zfs:
            parameters["devices"] = plan.disks.joined(separator: ",")
            parameters["raidlevel"] = plan.redundancy.rawValue
            parameters["compression"] = plan.compression
            parameters["ashift"] = String(plan.sectorSize)
        case .directory:
            parameters["device"] = plan.disks.first
            parameters["filesystem"] = plan.fileSystem.rawValue
        case .lvmthin, .lvm: parameters["device"] = plan.disks.first
        }
        return try TaskID(parsing: await api.call(.post, ["nodes", node, "disks", plan.shape.rawValue], parameters).decode())
    }

    /// With all that is in it. Its storage goes too, and its disks can serve again.
    public func destroy(_ pool: DiskPool, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        var parameters: Parameters = ["cleanup-config": "1", "cleanup-disks": "1"]
        let path: [String]
        switch pool.kind {
        case .lvm: path = ["lvm", pool.name]
        case .thin(let group):
            path = ["lvmthin", pool.name]
            parameters["volume-group"] = group
        case .zfs: path = ["zfs", pool.name]
        case .folder: path = ["directory", pool.name.split(separator: "/").last.map(String.init) ?? pool.name]
        }
        return try TaskID(parsing: await api.call(.delete, ["nodes", node, "disks"] + path, parameters).decode())
    }
}

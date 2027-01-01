import Foundation
import ProxmoxKit

/// A volume of the copy.
nonisolated struct VolumeCopy: Sendable {
    let id: Volume.ID
    let kind: Volume.Kind
    var size: Int64
    /// What is written in it, and so what it takes on its storage: all of a file, often little of a disk.
    var content: Int64
    let createdAt: Date
    let machine: Machine.ID?
    var notes: String?
    var isProtected = false
    /// What is inside a backup made here. Nobody looked inside the others.
    var backup: BackupCopy?

    struct BackupCopy: Sendable {
        let configuration: Configuration
        /// What each disk held.
        let contents: [Disk.ID: Int64]
    }

    /// `local-lvm`
    var storage: String { String(id.prefix { $0 != ":" }) }
    /// `vm-110-disk-1`
    var name: String { Self.name(in: id) }
    static func name(in id: Volume.ID) -> String { String(id.drop { $0 != ":" }.dropFirst()) }
    /// Where a file is on the host: `/var/lib/vz/template/iso/kali-linux.iso`.
    static func path(of id: Volume.ID) -> String {
        let (storage, parts) = (id.prefix { $0 != ":" }, name(in: id).split(separator: "/", maxSplits: 1).map(String.init))
        let folder = ["backup": "dump", "iso": "template/iso", "vztmpl": "template/cache"][parts.first ?? ""] ?? parts.first ?? ""
        return "\(storage == "local" ? "/var/lib/vz" : "/mnt/pve/\(storage)")/\(folder)/\(parts.last ?? "")"
    }
    /// The small drive Proxmox writes the settings of cloud-init on.
    var isCloudInit: Bool { name.hasSuffix("-cloudinit") }
}

/// The storages of the copy, and what is on them.
nonisolated struct StorageCopies: Sendable {
    private var storages: [Storage]
    private var volumes: [Volume.ID: VolumeCopy]
    /// What the volumes of each storage held when it was read.
    private let recordedContents: [String: Int64]

    init(_ storages: [Storage], holding volumes: [VolumeCopy]) {
        self.storages = storages
        self.volumes = Dictionary(uniqueKeysWithValues: volumes.map { ($0.id, $0) })
        recordedContents = Dictionary(grouping: volumes, by: \.storage).mapValues { $0.reduce(0) { $0 + $1.content } }
    }

    mutating func add(_ storage: Storage) { storages.append(storage) }

    /// What is on it stays there.
    mutating func hide(_ name: String) { storages.removeAll { $0.name == name } }

    mutating func remove(_ name: String) {
        hide(name)
        volumes = volumes.filter { $0.value.storage != name }
    }

    mutating func change(_ name: String, accepting kinds: Set<Volume.Kind>) {
        storages = storages.map { $0.name == name ? Storage(id: $0.id, name: name, node: $0.node, isShared: $0.isShared, usage: $0.usage, accepts: kinds) : $0 }
    }

    subscript(id: Volume.ID) -> VolumeCopy? {
        get { volumes[id] }
        set { volumes[id] = newValue }
    }

    /// With what has been written and deleted since they were read.
    var all: [Storage] {
        storages.map { storage in
            let usage = storage.usage.map { Usage(used: $0.used + growth(of: storage.name), total: $0.total) }
            return Storage(id: storage.id, name: storage.name, node: storage.node, isShared: storage.isShared, usage: usage, accepts: storage.accepts)
        }
    }

    func growth(of storage: String) -> Int64 {
        volumes(on: storage).reduce(0) { $0 + $1.content } - recordedContents[storage, default: 0]
    }

    func volumes(on storage: String) -> [VolumeCopy] {
        volumes.values.filter { $0.storage == storage }
    }

    /// Its disks, whether its configuration lists them or not.
    func disks(of machine: Machine.ID) -> [VolumeCopy] {
        volumes.values.filter { $0.machine == machine && [.virtualMachineDisk, .containerDisk].contains($0.kind) }.sorted { $0.name < $1.name }
    }

    func freeSpace(on storage: String) -> Int64 {
        all.first { $0.name == storage }?.usage?.free ?? 0
    }

    func check(_ storage: String, accepts kind: Volume.Kind) throws(ProxmoxError) {
        guard let storage = storages.first(where: { $0.name == storage }) else { throw .rejected("storage '\(storage)' does not exist") }
        guard !storage.accepts.contains(kind) else { return }
        switch kind {
        case .containerDisk: throw .rejected("storage '\(storage.name)' does not allow content type 'rootdir' (Container)")
        case .backup: throw .rejected("can't use storage '\(storage.name)' for backups - wrong content type")
        case .containerTemplate: throw .rejected("storage '\(storage.name)' does not support templates")
        case .installer: throw .rejected("storage '\(storage.name)' is not configured for content-type 'iso'")
        default: throw .invalid("storage", "storage '\(storage.name)' does not support vm images")
        }
    }

    /// The first name nobody has: `vm-110-disk-2`.
    func freeName(for machine: Machine.ID, on storage: String) -> String {
        let taken = Set(volumes(on: storage).map(\.name))
        let number = (0...).first { !taken.contains("vm-\(machine)-disk-\($0)") && !taken.contains("base-\(machine)-disk-\($0)") } ?? 0
        return "vm-\(machine)-disk-\(number)"
    }

    /// Makes a disk, under a name of its own unless it is given one.
    mutating func allocate(
        _ kind: Volume.Kind, of size: Int64, holding content: Int64 = 0, for machine: Machine.ID, on storage: String, named given: String? = nil
    ) throws(ProxmoxError) -> VolumeCopy {
        try check(storage, accepts: kind)
        let name = given ?? freeName(for: machine, on: storage)
        if volumes["\(storage):\(name)"] != nil { throw .rejected("lvcreate 'pve/\(name)' error:   Logical Volume \"\(name)\" already exists in volume group \"pve\"") }
        if content > freeSpace(on: storage) {
            throw .rejected("lvcreate 'pve/\(name)' error:   Cannot create new thin volume, free space in thin pool pve/data reached threshold.")
        }
        let volume = VolumeCopy(id: "\(storage):\(name)", kind: kind, size: size, content: content, createdAt: .now, machine: machine)
        volumes[volume.id] = volume
        return volume
    }

    /// A disk that changes hands takes the name it would have had if it had been made for its new machine.
    mutating func rename(_ id: Volume.ID, to name: String? = nil, for machine: Machine.ID) -> Volume.ID {
        guard let old = volumes.removeValue(forKey: id) else { return id }
        let name = name ?? freeName(for: machine, on: old.storage)
        let new = VolumeCopy(id: "\(old.storage):\(name)", kind: old.kind, size: old.size, content: old.content, createdAt: old.createdAt, machine: machine)
        volumes[new.id] = new
        return new.id
    }
}

import Foundation
import ProxmoxKit

/// The storages of the copy are where its machines and their disks are: it answers itself.
extension RecordedLink: StorageSetupLink {
    func storageDefinitions() -> [StorageDefinition] { setups }

    func add(_ storage: StorageDefinition, password: String?) throws(ProxmoxError) {
        if setups.contains(where: { $0.id == storage.id }) { throw .rejected("create storage failed: storage ID '\(storage.id)' already defined") }
        if let server = storage.options["server"], server.hasSuffix(".99") { throw .rejected("create storage failed: storage '\(storage.id)' is not online") }
        setups.append(storage)
        server.storages.add(Storage(
            id: "\(RecordedServer.node)/\(storage.id)", name: storage.id, node: RecordedServer.node, isShared: storage.isShared, usage: Usage(used: 12 << 30, total: 2 << 40),
            accepts: Set(storage.contents.map(Volume.Kind.init(content:)))
        ))
    }

    func change(_ storage: StorageDefinition, to new: StorageDefinition, password: String?) throws(ProxmoxError) {
        guard let index = setups.firstIndex(where: { $0.id == storage.id }) else { throw .rejected("storage '\(storage.id)' does not exist") }
        setups[index] = new
        server.storages.change(new.id, accepting: Set(new.contents.map(Volume.Kind.init(content:))))
        guard new.isOn != storage.isOn else { return }
        if new.isOn { asleep.removeValue(forKey: new.id).map { server.storages.add($0) } } else {
            asleep[new.id] = server.storages.all.first { $0.name == new.id }
            server.storages.hide(new.id)
        }
    }

    func removeStorage(_ id: StorageDefinition.ID) {
        setups.removeAll { $0.id == id }
        server.storages.remove(id)
    }

    func candidates(for kind: String, _ query: [String: String], seenFrom node: Node.ID) -> [String] {
        ["nfs": ["/volume1/proxmox", "/volume1/medias"], "cifs": ["proxmox", "public"], "pbs": ["main"], "lvm": ["pve"], "lvmthin": ["data"], "zfspool": []][kind] ?? []
    }

    /// As Proxmox reckons it, machine by machine.
    func pruning(of storage: Storage, keeping retention: Retention) -> [PruningVerdict] {
        let backups = server.storages.volumes(on: storage.name).filter { $0.kind == .backup }
        return Dictionary(grouping: backups, by: \.machine).flatMap { machine, backups -> [PruningVerdict] in
            let free = backups.filter { !$0.isProtected }.map(\.createdAt).sorted()
            let kept = Set(retention.course(then: free, in: .current).kept)
            return backups.map { PruningVerdict(volume: $0.id, machine: machine, createdAt: $0.createdAt, fate: $0.isProtected ? .protected : kept.contains($0.createdAt) ? .keep : .remove) }
        }
        .sorted { ($0.machine ?? 0, $1.createdAt ?? .distantPast) < ($1.machine ?? 0, $0.createdAt ?? .distantPast) }
    }

    func prune(_ storage: Storage, keeping retention: Retention) async throws(ProxmoxError) -> TaskID {
        let leaving = pruning(of: storage, keeping: retention).filter { $0.fate == .remove }.map(\.volume)
        return try await book.start("prunebackups", about: "", lasting: 1, writing: leaving.map { "Removing backup \($0)" }) { () async throws(ProxmoxError) in await self.drop(leaving) }
    }

    func send(_ file: LocalFile, to storage: Storage, progress: @escaping @Sendable (Double) -> Void) async throws(ProxmoxError) -> TaskID {
        for step in 1...20 {
            do { try await Task.sleep(for: .seconds(0.15 * book.pace)) } catch { throw .cancelled }
            progress(Double(step) / 20)
        }
        let (kind, folder): (Volume.Kind, String) = file.kind == .containerTemplate ? (.containerTemplate, "vztmpl") : (file.kind ?? .installer, file.kind == .installer ? "iso" : "import")
        let volume = VolumeCopy(id: "\(storage.name):\(folder)/\(file.name)", kind: kind, size: file.size, content: file.size, createdAt: .now, machine: nil)
        return try await book.start("imgcopy", about: "", lasting: 1, writing: ["starting file import from: /var/tmp/pveupload", "finished file import successfully"]) { () async throws(ProxmoxError) in await self.put(volume) }
    }

    private func put(_ volume: VolumeCopy) { server.storages[volume.id] = volume }

    private func drop(_ volumes: [Volume.ID]) { for volume in volumes { server.storages[volume] = nil } }
}

nonisolated extension RecordedServer {
    static let storageSetups: [StorageDefinition] = {
        var (local, disks) = (StorageDefinition(id: "local", kind: "dir"), StorageDefinition(id: "local-lvm", kind: "lvmthin"))
        (local.contents, local.options) = (["snippets", "backup", "iso", "vztmpl"], ["path": "/var/lib/vz"])
        (disks.contents, disks.options) = (["images", "rootdir"], ["vgname": "pve", "thinpool": "data"])
        return [local, disks]
    }()
}

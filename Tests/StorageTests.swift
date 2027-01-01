import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct StorageTests {
    private let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))

    private func storage(_ name: String) async throws -> Storage {
        await session.refresh()
        return try #require(session.snapshot?.storages.first { $0.name == name })
    }

    private func nas() -> StorageDefinition {
        var nas = StorageDefinition(id: "nas", kind: "nfs")
        (nas.contents, nas.options) = (["backup", "iso"], ["server": "192.168.1.10", "export": "/volume1/proxmox"])
        return nas
    }

    @Test func `storages of the same name are told apart once there are several hosts`() async throws {
        let local = try await storage("local")
        let alone = try #require(session.snapshot)
        #expect(alone.title(of: local) == "local")
        let both = ClusterSnapshot(nodes: alone.nodes + alone.nodes, machines: [], storages: [local])
        #expect(both.title(of: local) == "local sur \(local.node)")
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<1000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        try #require(condition())
    }

    @Test func `a storage is added, put to sleep, woken and removed`() async throws {
        let link = session.link.parts.storages
        try await link.add(nas(), password: nil)
        #expect(try await storage("nas").accepts == [.backup, .installer])
        await #expect(throws: ProxmoxError.self) { try await link.add(nas(), password: nil) }
        // Asleep, nothing shows it but the list of those that are set up.
        let known = try #require(try await link.storageDefinitions().first { $0.id == "nas" })
        var asleep = known
        asleep.isOn = false
        try await link.change(known, to: asleep, password: nil)
        await session.refresh()
        #expect(session.snapshot?.storages.contains { $0.name == "nas" } == false)
        #expect(try await link.storageDefinitions().first { $0.id == "nas" }?.isOn == false)
        try await link.change(asleep, to: known, password: nil)
        _ = try await storage("nas")
        try await link.removeStorage("nas")
        await session.refresh()
        #expect(session.snapshot?.storages.contains { $0.name == "nas" } == false)
    }

    @Test func `what a kind of storage is asked for has a place in Proxmox, and can be asked of the server`() {
        #expect(StorageKind.nfs.query(from: ["server": ""], password: "") == nil)
        #expect(StorageKind.nfs.query(from: ["server": "nas", "export": "/a"], password: "") == ["server": "nas"])
        #expect(StorageKind.pbs.query(from: ["server": "pbs"], password: "") == nil)
        #expect(StorageKind.cifs.query(from: ["server": "nas", "username": "aris"], password: "x") == ["server": "nas", "username": "aris", "password": "x"])
        for kind in StorageKind.allCases {
            #expect(kind.usualContents.isSubset(of: kind.contents.map(\.value)))
            // What cannot change later is asked for at once, in sight.
            #expect(kind.questions.allSatisfy { !StorageDefinition.fixed.contains($0.name) || !$0.isFine })
        }
    }

    @Test func `what is kept is what was shown before`() async throws {
        let (local, link) = (try await storage("local"), session.link.parts.storages)
        #expect(try await link.pruning(of: local, keeping: Retention([.last: 1])).allSatisfy { $0.fate == .keep })
        let before = try await session.link.volumes(on: local).filter { $0.kind == .backup }
        try await session.link.protect(before[0].id, true, on: local)
        let verdicts = try await link.pruning(of: local, keeping: Retention([.last: 1]))
        #expect(verdicts.first { $0.volume == before[0].id }?.fate == .protected)
        try await session.end(of: link.prune(local, keeping: Retention([.last: 1])))
        #expect(try await session.link.volumes(on: local).filter { $0.kind == .backup }.count == before.count)
    }

    @Test func `a file of this Mac arrives on the storage, whatever its name had in it`() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Mon système.iso")
        try Data("x".utf8).write(to: url)
        let local = try await storage("local")
        session.uploads.send(url, to: local, in: session)
        #expect(session.uploads.all.map(\.storage) == [local.id])
        try await wait { session.uploads.all.isEmpty }
        #expect(try await session.link.volumes(on: local).contains { $0.id == "local:iso/Mon_systeme.iso" })
    }

    @Test func `a machine that is gone comes back from its backup`() async throws {
        let local = try await storage("local")
        let backup = try #require(try await session.link.volumes(on: local).first { $0.machine == 120 })
        let recipe = try #require(RestoreRecipe(backup, on: local, as: 120))
        #expect(recipe.machine.name == "labo-jenkins" && recipe.machine.id == 120)
        let navigator = Navigator(server: session.id, memory: nil)
        session.workshop.make(recipe, comingFrom: .storage(local.id), in: session, followedBy: navigator)
        try await wait { session.workshop.makings.isEmpty }
        await session.refresh()
        #expect(session.snapshot?.machine(120) != nil)
        #expect(navigator.place.subject == .machine(120))
        // Nobody knows what is in a file whose name does not say it.
        #expect(RestoreRecipe(Volume(id: "local:backup/vieux.tar", kind: .backup, size: 1, createdAt: nil, machine: nil, notes: nil, isProtected: false), on: local, as: 121) == nil)
    }

    @Test func `a machine starts from what is on a storage, and what was being prepared is kept`() async throws {
        let local = try await storage("local")
        let installer = try #require(try await session.link.volumes(on: local).first { $0.kind == .installer })
        let workshop = session.workshop
        workshop.draft.password = "correct horse"
        let before = workshop.draft
        workshop.prepare(from: installer, on: local.node)
        #expect(workshop.draft.kind == .virtualMachine && workshop.draft.source == .stored(installer.id) && workshop.draft.node == local.node)
        #expect(workshop.aside.map(ObjectIdentifier.init) == [ObjectIdentifier(before)])
    }

    @Test func `the families of a storage are those it takes and those it still holds`() {
        let storage = Storage(id: "pve/a", name: "a", node: "pve", isShared: false, usage: nil, accepts: [.backup, .containerDisk, .virtualMachineDisk])
        let old = Volume(id: "a:iso/x.iso", kind: .installer, size: 1, createdAt: nil, machine: nil, notes: nil, isProtected: false)
        #expect(VolumeFamily.all(of: storage, holding: [old]) == [.disks, .backups, .installers])
    }
}

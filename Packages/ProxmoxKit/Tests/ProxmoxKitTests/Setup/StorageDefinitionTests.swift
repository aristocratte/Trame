import Testing
@testable import ProxmoxKit

struct StorageDefinitionTests {
    private static let list = #"[{"storage":"nas","type":"cifs","server":"192.168.1.9","share":"proxmox","username":"aris","content":"backup,iso","prune-backups":"keep-daily=7","digest":"abc","path":"/mnt/pve/nas"},{"storage":"local","type":"dir","path":"/var/lib/vz","content":"none","disable":1,"nodes":"pve","shared":0}]"#

    private func definitions() async throws -> [StorageDefinition] { try await StubServer("GET /storage", .data(Self.list)).client.storageDefinitions() }

    @Test func `a storage is read with what is particular to its kind`() async throws {
        let storages = try await definitions()
        #expect(storages.map(\.id) == ["local", "nas"])
        #expect(!storages[0].isOn && storages[0].contents.isEmpty && storages[0].nodes == ["pve"] && !storages[0].isShared)
        #expect(storages[1].options == ["server": "192.168.1.9", "share": "proxmox", "username": "aris", "path": "/mnt/pve/nas"])
        #expect(storages[1].retention == Retention([.daily: 7]))
    }

    @Test func `a change leaves out what cannot change, and the password when it was not typed`() async throws {
        let nas = try #require(try await definitions().last)
        let server = try StubServer("PUT /storage/nas", .data("{}"))
        var new = nas
        (new.contents, new.retention, new.options["smbversion"], new.options["share"]) = (["backup"], nil, "3.11", "ailleurs")
        try await server.client.change(nas, to: new, password: nil)
        #expect(server.requests.first?.body == "content=backup&smbversion=3.11&delete=prune-backups&digest=abc")
        // Nothing to say, nothing sent.
        try await server.client.change(nas, to: nas, password: nil)
        #expect(server.requests.count == 1)
    }

    @Test func `a new one goes with its password`() async throws {
        let server = try StubServer("POST /storage", .data("{}"))
        var nas = StorageDefinition(id: "nas", kind: "nfs")
        (nas.contents, nas.options) = (["iso", "backup"], ["server": "192.168.1.9", "export": "/volume1/pve", "options": ""])
        try await server.client.add(nas, password: "s3cret")
        #expect(server.requests.first?.body == "storage=nas&type=nfs&content=backup%2Ciso&export=%2Fvolume1%2Fpve&server=192.168.1.9&password=s3cret")
    }

    @Test func `a host is asked what there is, in the words of each kind`() async throws {
        let server = try StubServer(["GET /nodes/pve/scan/nfs": [.data(#"[{"path":"/volume1/pve","options":"*"}]"#)], "GET /nodes/pve/scan/zfs": [.data(#"[{"pool":"tank"}]"#)]])
        #expect(try await server.client.candidates(for: "nfs", ["server": "192.168.1.9"], seenFrom: "pve") == ["/volume1/pve"])
        #expect(try await server.client.candidates(for: "zfspool", [:], seenFrom: "pve") == ["tank"])
        #expect(try await server.client.candidates(for: "dir", [:], seenFrom: "pve").isEmpty)
    }

    @Test func `what would be pruned is known before it is`() async throws {
        let server = try StubServer("GET /nodes/pve/storage/local/prunebackups", .data(#"[{"volid":"local:backup/a","vmid":109,"ctime":1793065260,"mark":"remove","type":"lxc"},{"volid":"local:backup/b","ctime":1793065261,"mark":"protected","type":"unknown"}]"#))
        let storage = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.backup])
        #expect(try await server.client.pruning(of: storage, keeping: Retention([.last: 1])).map(\.fate) == [.remove, .protected])
        #expect(server.requests.first?.query == "prune-backups=keep-last%3D1")
    }
}

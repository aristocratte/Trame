import Testing
@testable import ProxmoxKit

struct HostOverviewTests {
    private static let task = #""UPID:pve:0000ABCD:00000001:6B308956:startall::root@pam:""#

    @Test func `machines are started and shut down by name, whatever they do with the server`() async throws {
        let server = try StubServer(["POST /nodes/pve/startall": [.data(Self.task)], "POST /nodes/pve/stopall": [.data(Self.task)]])
        _ = try await server.client.start([100, 109], on: "pve")
        _ = try await server.client.shutDown([109], on: "pve", cuttingPower: false)
        #expect(server.requests.map(\.body) == ["force=1&vms=100%2C109", "force-stop=0&vms=109"])
    }

    @Test func `the host is turned off by its own command`() async throws {
        let server = try StubServer("POST /nodes/pve/status", .data("null"))
        try await server.client.restart("pve")
        try await server.client.shutDown("pve")
        #expect(server.requests.map(\.body) == ["command=reboot", "command=shutdown"])
    }

    @Test func `notes go back with what they were read with, and leave when they are emptied`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/config": [.data(#"{"description":"Dans le placard\n","digest":"abc"}"#), .data("{}")], "PUT /nodes/pve/config": [.data("null")],
        ])
        let notes = try await server.client.notes(of: "pve")
        #expect(notes.text == "Dans le placard")
        try await server.client.write(notes: "Au grenier", of: "pve", over: notes)
        try await server.client.write(notes: "", of: "pve", over: server.client.notes(of: "pve"))
        #expect(server.requests.filter { $0.line.hasPrefix("PUT") }.map(\.body) == ["description=Au%20grenier&digest=abc", "delete=description"])
    }

    @Test func `machines that no job takes are known by their number`() async throws {
        let server = try StubServer("GET /cluster/backup-info/not-backed-up", .data(#"[{"name":"home-lab","type":"qemu","vmid":110},{"type":"lxc","vmid":100}]"#))
        #expect(try await server.client.machinesWithoutBackupJob() == [100, 110])
    }
}

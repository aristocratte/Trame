import Foundation
import Testing
@testable import ProxmoxKit

struct SnapshotTests {
    @Test func `newest first, without the present`() async throws {
        let server = try StubServer("GET /nodes/pve/qemu/110/snapshot", .data(#"""
        [{"name":"avant-sso","snaptime":1793071807,"description":"Point de reprise\n"},
         {"name":"avant-maj","snaptime":"1798342998","description":"","vmstate":1,"parent":"avant-sso"},
         {"name":"current","running":1,"parent":"avant-maj","digest":"b31c","description":"You are here!"}]
        """#))
        #expect(try await server.client.snapshots(of: .sample(.virtualMachine, id: 110)) == [
            Snapshot(id: "avant-maj", takenAt: Date(timeIntervalSince1970: 1_798_342_998), notes: nil, holdsMemory: true, parent: "avant-sso"),
            Snapshot(id: "avant-sso", takenAt: Date(timeIntervalSince1970: 1_793_071_807), notes: "Point de reprise", holdsMemory: false),
        ])
    }

    @Test func `notes can be written again, or taken away`() async throws {
        let server = try StubServer("PUT /nodes/pve/lxc/109/snapshot/avant-maj/config", .data("null"))
        try await server.client.write(notes: "Noyau 6.8\nSauvegardé", on: "avant-maj", of: .sample(.container))
        try await server.client.write(notes: "", on: "avant-maj", of: .sample(.container))
        #expect(server.requests.map(\.body) == ["description=Noyau%206.8%0ASauvegard%C3%A9", "description="])
    }

    @Test(arguments: [
        ("avant-maj_2", true), ("ab", true), ("a", false), ("", false), ("2-maj", false), ("avant maj", false), ("été", false),
        ("current", false), ("Current", false), (String(repeating: "a", count: 40), true), (String(repeating: "a", count: 41), false),
    ])
    func `names Proxmox takes`(name: String, isValid: Bool) {
        #expect(Snapshot.isValid(name: name) == isValid)
    }
}

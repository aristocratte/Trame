import Foundation
import Testing
@testable import ProxmoxKit

struct VolumeTests {
    private static let storage = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.backup])

    @Test func `newest first, whatever they are`() async throws {
        let server = try StubServer("GET /nodes/pve/storage/local/content", .data(#"""
        [{"content":"iso","volid":"local:iso/debian-12.8.0-amd64-netinst.iso","size":661651456,"ctime":1735835157,"format":"iso"},
         {"content":"backup","volid":"local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst","size":17331114004,"ctime":1793065260,"vmid":109,
          "notes":"web","protected":1,"format":"tar.zst","subtype":"lxc"},
         {"content":"rootdir","volid":"local-lvm:vm-100-disk-0","size":2147483648,"ctime":"1793948366","vmid":"100","format":"raw"},
         {"content":"import","volid":"local:import/disk.ova","format":"ova"}]
        """#))
        #expect(try await server.client.volumes(on: Self.storage) == [
            Volume(id: "local-lvm:vm-100-disk-0", kind: .containerDisk, size: 2_147_483_648, createdAt: Date(timeIntervalSince1970: 1_793_948_366), machine: 100, notes: nil, isProtected: false),
            Volume(
                id: "local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst", kind: .backup, size: 17_331_114_004,
                createdAt: Date(timeIntervalSince1970: 1_793_065_260), machine: 109, notes: "web", isProtected: true
            ),
            Volume(id: "local:iso/debian-12.8.0-amd64-netinst.iso", kind: .installer, size: 661_651_456, createdAt: Date(timeIntervalSince1970: 1_735_835_157), machine: nil, notes: nil, isProtected: false),
            Volume(id: "local:import/disk.ova", kind: .other("import"), size: 0, createdAt: nil, machine: nil, notes: nil, isProtected: false),
        ])
    }

    @Test(arguments: [
        ("local:backup/vzdump-lxc-109.tar.zst", "vzdump-lxc-109.tar.zst"), ("local-lvm:vm-100-disk-0", "vm-100-disk-0"), ("nas:109/vm-109-disk-0.qcow2", "vm-109-disk-0.qcow2"),
    ])
    func `a name without its place`(id: String, name: String) {
        #expect(Volume(id: id, kind: .backup, size: 0, createdAt: nil, machine: nil, notes: nil, isProtected: false).name == name)
    }

    @Test func `notes and protection of a backup`() async throws {
        let backup = "GET /nodes/pve/storage/local/content/local:backup/a.tar.zst"
        let server = try StubServer([
            backup: [.data(#"{"path":"/var/lib/vz/dump/a.tar.zst","size":1,"used":1,"format":"tar.zst","notes":"Avant Debian 13\nNoyau 6.8","protected":1}"#), .data(#"{"format":"tar.zst"}"#)],
            "PUT /nodes/pve/storage/local/content/local:backup/a.tar.zst": [.data("null")],
        ])
        let client = server.client
        #expect(try await client.notes(on: "local:backup/a.tar.zst", of: Self.storage) == "Avant Debian 13\nNoyau 6.8")
        #expect(try await client.notes(on: "local:backup/a.tar.zst", of: Self.storage) == "")
        try await client.write(notes: "", on: "local:backup/a.tar.zst", of: Self.storage)
        try await client.protect("local:backup/a.tar.zst", true, on: Self.storage)
        try await client.protect("local:backup/a.tar.zst", false, on: Self.storage)
        #expect(server.requests.dropFirst(2).map(\.body) == ["notes=", "protected=1", "protected=0"])
        #expect(server.requests.last?.line == "PUT /nodes/pve/storage/local/content/local%3Abackup%2Fa.tar.zst")
    }

    @Test func `the settings of a machine, read in its backup`() async throws {
        let server = try StubServer("GET /nodes/pve/vzdump/extractconfig", .data(#""arch: amd64\ncores: 2\n""#))
        #expect(try await server.client.configuration(in: "local:backup/a.tar.zst", on: "pve") == "arch: amd64\ncores: 2\n")
        #expect(server.requests.first?.query == "volume=local%3Abackup%2Fa.tar.zst")
    }

    @Test func `deleting names the whole volume`() async throws {
        let upid = "UPID:pve:0029A489:0F29D5D6:6B308956:imgdel:109@local:root@pam!trame:"
        let server = try StubServer("DELETE /nodes/pve/storage/local/content/local:backup/a.tar.zst", .data(#""\#(upid)""#))
        #expect(try await server.client.delete("local:backup/a.tar.zst", from: Self.storage).rawValue == upid)
        #expect(server.requests.first?.line == "DELETE /nodes/pve/storage/local/content/local%3Abackup%2Fa.tar.zst")
    }
}

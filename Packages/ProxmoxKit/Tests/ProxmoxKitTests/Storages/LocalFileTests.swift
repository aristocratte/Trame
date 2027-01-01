import Foundation
import Testing
@testable import ProxmoxKit

struct LocalFileTests {
    private func file(_ name: String, holding text: String) throws -> LocalFile {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        return try #require(LocalFile(url))
    }

    private static let storage = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.installer])

    @Test func `a file goes as Proxmox reads it, what it is first`() async throws {
        let server = try StubServer("POST /nodes/pve/storage/local/upload", .data(#""UPID:pve:0000C530:01A2B3C4:6590F1A2:imgcopy::root@pam:""#))
        let text = String(repeating: "Trame", count: 500_000)
        let task = try await server.client.send(file("Débian 13 (test).iso", holding: text), to: Self.storage) { _ in }
        #expect(task.node == "pve")
        let request = try #require(server.requests.first)
        let boundary = try #require(request.headers["Content-Type"]?.split(separator: "boundary=").last)
        #expect(request.body == "--\(boundary)\r\nContent-Disposition: form-data; name=\"content\"\r\n\r\niso\r\n--\(boundary)\r\nContent-Disposition: form-data; name=\"filename\"; filename=\"Debian_13__test_.iso\"\r\nContent-Type: application/octet-stream\r\n\r\n\(text)\r\n--\(boundary)--\r\n")
        #expect(request.headers["Content-Length"] == String(request.body.utf8.count))
    }

    @Test(arguments: [("a.iso", Volume.Kind.installer), ("a.IMG", .installer), ("a.tar.zst", .containerTemplate), ("a.qcow2", .other("import")), ("a.zip", nil)] as [(String, Volume.Kind?)])
    func `a file is what its name says`(name: String, kind: Volume.Kind?) throws { #expect(try file(name, holding: "").kind == kind) }

    @Test func `what Proxmox would refuse is not sent`() async throws {
        let server = try StubServer([:])
        await #expect(throws: ProxmoxError.self) { _ = try await server.client.send(file("a.zip", holding: "x"), to: Self.storage) { _ in } }
        #expect(server.requests.isEmpty)
    }
}

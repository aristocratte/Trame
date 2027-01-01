import CryptoKit
import Foundation
import Testing
@testable import ProxmoxKit

struct WebSocketHandshakeTests {
    private func handshake(with server: String = "https://pve.lan:8006", credential: Credential = .token(.sample)) throws -> WebSocketHandshake {
        var request = URLRequest(url: try #require(URL(string: "\(server)/api2/extjs/nodes/pve/lxc/109/vncwebsocket?port=5900&vncticket=a%2Bb%3D")))
        credential.sign(&request)
        return WebSocketHandshake(request)
    }

    private func fields(_ handshake: WebSocketHandshake) -> [String: String] {
        let lines = String(decoding: handshake.question, as: UTF8.self).components(separatedBy: "\r\n")
        return Dictionary(uniqueKeysWithValues: lines.dropFirst().compactMap { line in
            line.firstRange(of: ": ").map { (String(line[..<$0.lowerBound]), String(line[$0.upperBound...])) }
        })
    }

    private func agreement(to handshake: WebSocketHandshake) throws -> Data {
        let key = try #require(fields(handshake)["Sec-WebSocket-Key"])
        let proof = Data(Insecure.SHA1.hash(data: Data("\(key)258EAFA5-E914-47DA-95CA-C5AB0DC85B11".utf8))).base64EncodedString()
        return Data("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: upgrade\r\nsec-websocket-accept: \(proof)\r\n\r\n".utf8)
    }

    @Test func `the request is a WebSocket's, signed like any other`() throws {
        let handshake = try handshake()
        let text = String(decoding: handshake.question, as: UTF8.self)
        #expect(text.hasPrefix("GET /api2/extjs/nodes/pve/lxc/109/vncwebsocket?port=5900&vncticket=a%2Bb%3D HTTP/1.1\r\n"))
        #expect(text.hasSuffix("\r\n\r\n"))
        let fields = fields(handshake)
        #expect(fields["Host"] == "pve.lan:8006")
        #expect(fields["Upgrade"] == "websocket")
        #expect(fields["Connection"] == "Upgrade")
        #expect(fields["Sec-WebSocket-Version"] == "13")
        #expect(fields["Sec-WebSocket-Key"].flatMap { Data(base64Encoded: $0) }?.count == 16)
        #expect(fields["Authorization"] == APIToken.sample.authorizationHeader)
        #expect(try self.fields(self.handshake())["Sec-WebSocket-Key"] != fields["Sec-WebSocket-Key"])
    }

    @Test func `an IPv6 address keeps its brackets`() throws {
        #expect(try fields(handshake(with: "https://[fd00::1]:8006"))["Host"] == "[fd00::1]:8006")
    }

    @Test(arguments: [1, 40, 1000])
    func `an agreement is read however it is cut, and what follows it is not lost`(size: Int) throws {
        var handshake = try handshake()
        let answer = try agreement(to: handshake)
        // As much as there can be in front of the first frames.
        var rest = answer + Data(repeating: 7, count: 65_000), early: Data?
        while early == nil, !rest.isEmpty {
            early = try handshake.read(rest.prefix(size))
            rest = rest.dropFirst(size)
        }
        #expect(try #require(early) + rest == Data(repeating: 7, count: 65_000))
    }

    @Test(arguments: [
        // The agreement to another request.
        "HTTP/1.1 101 Switching Protocols\r\nSec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n\r\n",
        "HTTP/1.1 101 Switching Protocols\r\n\r\n",
        "SSH-2.0-OpenSSH_9.2p1\r\n\r\n",
    ])
    func `an answer that proves nothing is not Proxmox's`(answer: String) throws {
        var handshake = try handshake()
        #expect(throws: ProxmoxError.notProxmox) {
            _ = try handshake.read(Data(answer.utf8))
            _ = try handshake.read(nil)
        }
    }

    @Test func `an answer without an end is not read for ever`() throws {
        var handshake = try handshake()
        _ = try handshake.read(Data("HTTP/1.1 200 OK\r\n".utf8))
        #expect(throws: ProxmoxError.notProxmox) {
            for _ in 0..<100 { _ = try handshake.read(Data("X-Field: \(String(repeating: "x", count: 1000))\r\n".utf8)) }
        }
    }

    @Test func `a refusal is explained once it is whole, or as far as it came`() throws {
        let body = #"{"success":0,"data":null,"status":500,"message":"no such VM\n"}"#
        let head = "HTTP/1.1 200 OK\r\nContent-Length: \(body.utf8.count)\r\n\r\n"
        var handshake = try handshake()
        #expect(try handshake.read(Data(head.utf8)) == nil)
        #expect(try handshake.read(Data(body.utf8.dropLast())) == nil)
        #expect(throws: ProxmoxError.rejected("no such VM")) { try handshake.read(Data(body.utf8.suffix(1))) }

        var cut = try self.handshake()
        #expect(try cut.read(Data("HTTP/1.1 401 No ticket\r\nContent-Length: 10\r\n\r\n".utf8)) == nil)
        #expect(throws: ProxmoxError.signInRefused) { try cut.read(nil) }
    }
}

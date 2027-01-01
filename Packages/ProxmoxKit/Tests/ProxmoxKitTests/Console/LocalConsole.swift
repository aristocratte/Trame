import CryptoKit
import Foundation
import Network
import Security
import Synchronization
import Testing
@testable import ProxmoxKit

/// A Proxmox host on the loopback interface. It takes the calls that lead to a console, then a WebSocket, and is as particular about it as the real one.
final class LocalConsole: Sendable {
    /// The same for all: openssl needs a moment to make one.
    private nonisolated(unsafe) static let certificate = Result { try ThrowawayCertificate(commonName: "pve.test") }

    static let running = StubServer.Reply.data(#"{"status":"running","serial":1}"#)
    static let ticket = "PVEVNC:6B308956::c2lnbg+/=="
    static let pass = StubServer.Reply.data(
        #"{"port":"5900","ticket":"\#(ticket)","user":"root@pam!trame","upid":"UPID:pve:0029A489:0F29D5D6:6B308956:vncproxy:109:root@pam!trame:"}"#
    )

    let address: ServerAddress
    let trust: ServerTrust
    private let listener: NWListener
    private let host: Task<Void, Never>
    private let log: Log

    private final class Log: Sendable {
        let requests = Mutex<[String]>([])
        let (ends, end) = AsyncStream.makeStream(of: Result<Void, any Error>.self)
    }

    /// `replies` are found by command, and what is not there works as it should. `machine` is what stands behind the port of the console.
    init(
        _ replies: [String: StubServer.Reply] = [:],
        machine: @escaping @Sendable (Visitor) async throws -> Void = { try await $0.accept() }
    ) async throws {
        let own = try Self.certificate.get()
        trust = .pinned(CertificateFingerprint(certificate: own.der))
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, own.identity)
        let parameters = NWParameters(tls: tls)
        // Loopback only, so that the firewall has nothing to ask.
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)

        let log = Log()
        self.log = log
        let replies = ["current": Self.running, "termproxy": Self.pass, "vncproxy": Self.pass].merging(replies) { $1 }
        let (visits, visit) = AsyncStream.makeStream(of: NWConnection.self)
        listener.newConnectionHandler = { visit.yield($0) }
        // Started from the test, so that what the machine expects and does not get counts for that test.
        host = Task {
            await withDiscardingTaskGroup { group in
                for await connection in visits {
                    connection.start(queue: DispatchQueue(label: "LocalConsole"))
                    group.addTask { await Self.receive(Visitor(connection), replies, machine, log) }
                }
            }
        }

        let (states, change) = AsyncStream.makeStream(of: NWListener.State.self)
        listener.stateUpdateHandler = { change.yield($0) }
        listener.start(queue: DispatchQueue(label: "LocalConsole"))
        for await state in states {
            if case .ready = state { break }
            if case .failed(let error) = state { throw error }
        }
        address = try ServerAddress(parsing: "127.0.0.1:\(listener.port?.rawValue ?? 0)")
    }

    deinit {
        listener.cancel()
        host.cancel()
    }

    private static func receive(
        _ visitor: Visitor, _ replies: [String: StubServer.Reply], _ machine: @Sendable (Visitor) async throws -> Void, _ log: Log
    ) async {
        while let request = try? await visitor.request() {
            log.requests.withLock { $0.append(request) }
            let path = request.split(separator: " ")[1].prefix { $0 != "?" }
            do {
                if let reply = replies[String(path.split(separator: "/").last ?? "")] {
                    try await visitor.answer(reply)
                    continue
                }
                try await visitor.upgrade(request)
                try await machine(visitor)
                log.end.yield(.success(()))
            } catch {
                log.end.yield(.failure(error))
            }
            return await visitor.hangUp()
        }
    }

    var client: ProxmoxClient { ProxmoxClient(address: address, trust: trust, token: .sample) }

    /// What got through the TLS handshake, in order.
    var requests: [String] { log.requests.withLock { $0 } }

    /// Waits until the machine has nothing more to do on the line, and says what it was not happy with.
    func machineIsDone() async throws {
        for await end in log.ends { return try end.get() }
    }
}

/// One connection to a `LocalConsole`, seen from the host.
actor Visitor {
    enum Complaint: Error, Equatable {
        case gone
        /// What makes Proxmox hang up.
        case fragmented, compressed, unmasked, tooLarge(Int)
    }

    private let connection: NWConnection
    private var raw = Data()
    private var heard = Data()
    private(set) var pings = 0
    /// How many frames it took to say what has been heard.
    private(set) var frames = 0

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    fileprivate func request() async throws -> String {
        while true {
            if let end = raw.firstRange(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: raw[..<end.upperBound], as: UTF8.self)
                raw = Data(raw[end.upperBound...])
                let length = head.firstMatch(of: /(?i)content-length: *([0-9]+)/).flatMap { Int($0.1) } ?? 0
                return head + String(decoding: try await take(length), as: UTF8.self)
            }
            try await fetch()
        }
    }

    fileprivate func answer(_ reply: StubServer.Reply) async throws {
        let (status, body) = switch reply {
        case .data(let json): (200, #"{"success":1,"data":\#(json)}"#)
        case .http(let status, let body): (status, body)
        case .failure, .silence: (0, "")
        }
        // Silence is an answer too.
        if status > 0 { try await send(Data("HTTP/1.1 \(status) Whatever\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)".utf8)) }
    }

    fileprivate func upgrade(_ request: String) async throws {
        let key = try #require(request.firstMatch(of: /(?i)sec-websocket-key: *(\S+)/)).1
        let proof = Data(Insecure.SHA1.hash(data: Data("\(key)258EAFA5-E914-47DA-95CA-C5AB0DC85B11".utf8))).base64EncodedString()
        try await send(Data("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: upgrade\r\nSec-WebSocket-Accept: \(proof)\r\n\r\n".utf8))
    }

    /// Lets in whoever greets as `termproxy` wants it.
    func accept(saying first: String = "") async throws {
        #expect(try await hearLine() == "root@pam!trame:\(LocalConsole.ticket)")
        try await say("OK\(first)")
    }

    func say(_ text: String) async throws { try await say(Data(text.utf8)) }

    /// In one frame, as Proxmox sends whatever it has.
    func say(_ bytes: Data) async throws { try await send(Self.frame(bytes)) }

    static func frame(_ payload: Data, first: UInt8 = 0x82) -> Data {
        var frame = Data([first])
        switch payload.count {
        case ...125: frame.append(UInt8(payload.count))
        case ...65_535: frame += [126, UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)]
        default: frame += [127] + (0..<8).reversed().map { UInt8(truncatingIfNeeded: payload.count >> ($0 * 8)) }
        }
        return frame + payload
    }

    /// Any bytes, frames or not.
    func send(_ bytes: Data) async throws {
        let error = await withCheckedContinuation { continuation in
            connection.send(content: bytes, completion: .contentProcessed { continuation.resume(returning: $0) })
        }
        if let error { throw error }
    }

    /// Exactly that much of what was sent, whatever the frames.
    func hear(_ count: Int) async throws -> Data {
        while heard.count < count { try await readFrame() }
        defer { heard = Data(heard.dropFirst(count)) }
        return heard.prefix(count)
    }

    func hearText(_ count: Int) async throws -> String { String(decoding: try await hear(count), as: UTF8.self) }

    func hearLine() async throws -> String {
        while !heard.contains(UInt8(ascii: "\n")) { try await readFrame() }
        let line = heard.prefix { $0 != UInt8(ascii: "\n") }
        heard = Data(heard.dropFirst(line.count + 1))
        return String(decoding: line, as: UTF8.self)
    }

    func hearPing() async throws {
        let before = pings
        while pings == before { try await readFrame() }
    }

    /// Returns once the other side has gone.
    func waitForGoodbye() async throws {
        do { while true { try await readFrame() } } catch Complaint.gone {}
    }

    /// As Proxmox does it: no goodbye in the WebSocket, the connection just ends.
    func hangUp() { connection.cancel() }

    /// What a host answers when a key arrives for a line it no longer has.
    func reset() { connection.forceCancel() }

    private func readFrame() async throws {
        let head = [UInt8](try await take(2))
        var length = Int(head[1] & 0x7F)
        if length > 125 { length = try await take(length == 126 ? 2 : 8).reduce(0) { $0 << 8 | Int($1) } }
        if head[0] & 0x80 == 0 { throw Complaint.fragmented }
        if head[0] & 0x70 != 0 { throw Complaint.compressed }
        if head[1] & 0x80 == 0 { throw Complaint.unmasked }
        if length > 128 * 1024 { throw Complaint.tooLarge(length) }

        let mask = [UInt8](try await take(4))
        let payload = Data(try await take(length).enumerated().map { $0.element ^ mask[$0.offset & 3] })
        switch head[0] & 0x0F {
        case 0x1, 0x2: (heard, frames) = (heard + payload, frames + 1)
        case 0x8: throw Complaint.gone
        case 0x9:
            pings += 1
            try await send(Self.frame(payload, first: 0x8A))
        default: break
        }
    }

    private func take(_ count: Int) async throws -> Data {
        while raw.count < count { try await fetch() }
        defer { raw = Data(raw.dropFirst(count)) }
        return raw.prefix(count)
    }

    private func fetch() async throws {
        let bytes = await withCheckedContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { bytes, _, _, _ in continuation.resume(returning: bytes) }
        }
        guard let bytes, !bytes.isEmpty else { throw Complaint.gone }
        raw += bytes
    }
}

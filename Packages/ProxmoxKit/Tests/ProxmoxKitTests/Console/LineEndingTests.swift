import Foundation
import Network
import Security
import Testing
@testable import ProxmoxKit

/// How a line fails to open, breaks, ends, and is let go of. The terminal stands for both kinds of line.
@Suite(.timeLimit(.minutes(1)))
struct LineEndingTests {
    private static let machine = Machine.sample(.container)

    /// What came out before the end, if the line does not break.
    private func rest(of line: any TerminalLine) async throws -> String {
        var bytes = Data()
        for try await part in line.output { bytes += part }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func failure(_ server: LocalConsole, _ machine: Machine = machine) async -> ProxmoxError? {
        await #expect(throws: ProxmoxError.self) { try await server.client.terminal(of: machine) }
    }

    // What there is to connect to

    @Test func `a machine that is off is not asked for a console`() async throws {
        let server = try await LocalConsole(["current": .data(#"{"status":"stopped","serial":1}"#)])
        #expect(await failure(server) == .rejected("The machine is off."))
        #expect(server.requests.count == 1)
    }

    @Test func `a virtual machine needs a serial port, a container does not`() async throws {
        let server = try await LocalConsole(["current": .data(#"{"status":"running"}"#)])
        #expect(await failure(server, .sample(.virtualMachine)) == .rejected("This virtual machine has no serial port."))
        #expect(server.requests.count == 1)
        try await server.client.terminal(of: Self.machine).close()
    }

    @Test func `a missing right comes with the name Proxmox gives it`() async throws {
        let server = try await LocalConsole(["termproxy": .refusal(status: 403, message: #"Permission check failed (/vms/109, VM.Console)\n"#)])
        #expect(await failure(server) == .forbidden("Permission check failed (/vms/109, VM.Console)"))
    }

    @Test func `a port that never gets ready is Proxmox's own message`() async throws {
        let message = "Timeout while waiting for port '5900' to get ready!"
        let server = try await LocalConsole(["termproxy": .refusal(status: 500, message: message)])
        #expect(await failure(server) == .rejected(message))
    }

    // Opening

    @Test func `a greeting that is turned down says since when a token is good enough`() async throws {
        let server = try await LocalConsole { _ = try await $0.hearLine() }
        guard case .rejected(let message) = await failure(server) else {
            Issue.record("expected .rejected")
            return
        }
        #expect(message.contains("8.4.19") && message.contains("9.1.9"))
    }

    @Test func `something else than a terminal behind the port is noticed`() async throws {
        let server = try await LocalConsole { try await $0.say("RFB 003.008\n") }
        #expect(await failure(server) == .unexpectedResponse("termproxy: expected OK"))
    }

    @Test(arguments: [
        (StubServer.Reply.refusal(status: 401, message: #"permission denied - invalid PVEVNC ticket\n"#), ProxmoxError.rejected("The console has expired. Open it again.")),
        (.refusal(status: 500, message: #"Configuration file 'nodes/pve/lxc/109.conf' does not exist\n"#), .rejected("Configuration file 'nodes/pve/lxc/109.conf' does not exist")),
        // A reverse proxy that keeps the wish for a WebSocket to itself: Proxmox answers what it is asked.
        (.data(#"{"port":"5900"}"#), .rejected("Something in front of Proxmox does not let WebSockets through.")),
        (.http(426, "Upgrade Required"), .rejected("Something in front of Proxmox does not let WebSockets through.")),
        (.http(502, "<html>Bad Gateway</html>"), .unreachable("HTTP 502")),
    ])
    func `a WebSocket that is refused says why`(reply: StubServer.Reply, expected: ProxmoxError) async throws {
        let server = try await LocalConsole(["vncwebsocket": reply])
        #expect(await failure(server) == expected)
    }

    /// Nobody behind the port any more: Proxmox does not answer at all. Or a terminal that takes the greeting and stops there.
    @Test(arguments: [true, false])
    func `a console that says nothing is given up after a while`(refusesTheSocket: Bool) async throws {
        let (heard, hears) = AsyncStream.makeStream(of: Void.self)
        let server = try await LocalConsole(refusesTheSocket ? ["vncwebsocket": .silence] : [:]) { machine in
            _ = try await machine.hearLine()
            hears.yield()
            try await machine.waitForGoodbye()
        }
        let clock = ManualClock()
        let opening = Task { try await server.client.terminal(of: Self.machine, on: clock) }
        #expect(await clock.nextNap() == .seconds(15))
        if !refusesTheSocket { for await _ in heard { break } }
        clock.advance(by: .seconds(15))
        await #expect(throws: ProxmoxError.unreachable("No answer within 15 seconds.")) { try await opening.value }
        if !refusesTheSocket { try await server.machineIsDone() }
    }

    @Test func `another certificate than the accepted one stops everything before the credential leaves`() async throws {
        let server = try await LocalConsole()
        let other = ServerTrust.pinned(CertificateFingerprint(certificate: Data("another".utf8)))
        for trust in [other, .system] {
            // The WebSocket alone: a call before it would already have failed.
            let api = ProxmoxAPI(address: server.address, trust: trust, credential: .token(.sample))
            let socket = try api.webSocket(Self.machine.path + ["vncwebsocket"], ["port": "5900", "vncticket": LocalConsole.ticket])
            let error = await #expect(throws: ProxmoxError.self) { try await socket.open(within: .seconds(30), on: ContinuousClock()) {} }
            guard case .untrustedCertificate(let presented) = error else {
                Issue.record("unexpected error: \(String(describing: error))")
                return
            }
            #expect(ServerTrust.pinned(presented.fingerprint) == server.trust)
        }
        #expect(server.requests.isEmpty)
    }

    /// With the rule `.system`, the name is all that tells this server from any other site whose certificate is valid.
    @Test(arguments: ["localhost", "127.0.0.1"])
    func `whoever judges a certificate is told which server it has to be for`(host: String) async throws {
        let server = try await LocalConsole()
        let (names, name) = AsyncStream.makeStream(of: [String].self)
        let queue = DispatchQueue(label: "judge")
        let parameters = WebSocket.parameters(for: host, on: queue) { chain in
            var policies: CFArray?
            SecTrustCopyPolicies(chain, &policies)
            name.yield((policies as? [SecPolicy] ?? []).map { policy in
                let properties = SecPolicyCopyProperties(policy) as? [CFString: Any] ?? [:]
                return "\(properties[kSecPolicyOid] as? String == kSecPolicyAppleSSL as String ? "TLS" : "other") for \(properties[kSecPolicyName] ?? "anybody")"
            })
            return false
        }
        let connection = NWConnection(host: .init(host), port: .init(integerLiteral: UInt16(server.address.port)), using: parameters)
        defer { connection.cancel() }
        connection.start(queue: queue)
        for await names in names {
            #expect(names == ["TLS for \(host)"])
            break
        }
        #expect(server.requests.isEmpty)
    }

    @Test func `nobody at that address`() async throws {
        let api = ProxmoxAPI(address: try ServerAddress(parsing: "127.0.0.1:1"), trust: .system, credential: .token(.sample))
        let error = await #expect(throws: ProxmoxError.self) {
            try await api.webSocket([], [:]).open(within: .seconds(30), on: ContinuousClock()) {}
        }
        guard case .unreachable(let reason) = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
        #expect(reason.contains("Connection refused"))
    }

    @Test func `cancelled while it opens, a line leaves nothing behind`() async throws {
        let (heard, hears) = AsyncStream.makeStream(of: Void.self)
        let server = try await LocalConsole { machine in
            _ = try await machine.hearLine()
            hears.yield()
            try await machine.waitForGoodbye()
        }
        let opening = Task { try await server.client.terminal(of: Self.machine) }
        for await _ in heard { break }
        opening.cancel()
        await #expect(throws: ProxmoxError.cancelled) { try await opening.value }
        try await server.machineIsDone()
    }

    @Test func `cancelled before it begins, a line does not wait for anything`() async throws {
        let server = try await LocalConsole()
        let socket = try ProxmoxAPI(address: server.address, trust: server.trust).webSocket([], [:])
        let opening = Task {
            while !Task.isCancelled { await Task.yield() }
            try await socket.open(within: .seconds(30), on: ContinuousClock()) {}
        }
        opening.cancel()
        await #expect(throws: ProxmoxError.cancelled) { try await opening.value }
        #expect(server.requests.isEmpty)
    }

    // The end

    @Test func `a machine that hangs up ends the line, and nothing can be typed any more`() async throws {
        let server = try await LocalConsole { try await $0.accept(saying: "logout\r\n") }
        let line = try await server.client.terminal(of: Self.machine)
        #expect(try await rest(of: line) == "logout\r\n")
        await #expect(throws: ProxmoxError.unreachable("The other side has hung up.")) { try await line.type(Data("a".utf8)) }
        await #expect(throws: ProxmoxError.self) { try await line.resize(columns: 80, rows: 24) }
    }

    /// The host answers a key for a line it has already closed with a reset. That is how `exit` ends when somebody types on.
    @Test func `hanging up while somebody types is not a broken line`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept(saying: "bye")
            _ = try await machine.hear(5)
            await machine.reset()
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await line.type(Data("q".utf8))
        #expect("bye".hasPrefix(try await rest(of: line)))
    }

    @Test func `a proxy that says goodbye properly ends the line too`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept(saying: "last words")
            try await machine.send(Visitor.frame(Data([0x03, 0xE9]), first: 0x88))
            try await machine.waitForGoodbye()
        }
        #expect(try await rest(of: server.client.terminal(of: Self.machine)) == "last words")
        try await server.machineIsDone()
    }

    @Test(arguments: [
        Data([0xC2, 1, 65]),            // An extension nobody agreed on.
        Data([0x82, 0x81, 0, 0, 0, 0, 65]), // Masked, which only a client does.
        Data([0x83, 0]),                // A kind that does not exist.
        Data([0x89, 126, 1, 0]),        // A ping too long to be one.
    ])
    func `what is not a WebSocket breaks the line`(noise: Data) async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept(saying: "fine")
            try await machine.send(noise)
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        await #expect(throws: ProxmoxError.unexpectedResponse("WebSocket: not a frame")) { try await rest(of: line) }
        try await server.machineIsDone()
    }

    @Test func `a frame that lies about its length costs nothing`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            // Eight exabytes, it says.
            try await machine.send(Data([0x82, 127, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]) + Data("three".utf8))
        }
        #expect(try await rest(of: server.client.terminal(of: Self.machine)) == "three")
    }

    // Letting go

    @Test func `closing ends the line quietly, as often as one likes`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept(saying: "$ ")
            #expect(try await machine.hearText(9) == "0:5:exit\r")
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await line.type(Data("exit\r".utf8))
        line.close()
        line.close()
        #expect("$ ".hasPrefix(try await rest(of: line)))
        await #expect(throws: ProxmoxError.cancelled) { try await line.type(Data("a".utf8)) }
        // What was typed before the end still arrives.
        try await server.machineIsDone()
    }

    @Test func `closing frees whoever is waiting for the machine to speak`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        let reading = Task { try await rest(of: line) }
        try await Task.sleep(for: .milliseconds(50))
        line.close()
        #expect(try await reading.value == "")
        try await server.machineIsDone()
    }

    @Test func `cancelling whoever reads closes the line`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        let reading = Task { try await rest(of: line) }
        try await Task.sleep(for: .milliseconds(50))
        reading.cancel()
        _ = try await reading.value
        try await server.machineIsDone()
    }

    @Test func `cancelling whoever reads closes the line, even when that one is busy elsewhere`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept(saying: "x")
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        let (read, reads) = AsyncStream.makeStream(of: Void.self)
        let reading = Task {
            for try await _ in line.output {
                reads.yield()
                while !Task.isCancelled { await Task.yield() }
            }
        }
        for await _ in read { break }
        reading.cancel()
        try await reading.value
        try await server.machineIsDone()
        await #expect(throws: ProxmoxError.cancelled) { try await line.type(Data("a".utf8)) }
    }

    @Test func `a line that everybody has forgotten closes by itself`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            try await machine.waitForGoodbye()
        }
        do { _ = try await server.client.terminal(of: Self.machine) }
        try await server.machineIsDone()
    }

    @Test func `the output alone keeps the line open`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            try await Task.sleep(for: .milliseconds(100))
            try await machine.say("still here")
        }
        let output = try await server.client.terminal(of: Self.machine).output
        var bytes = Data()
        for try await part in output { bytes += part }
        #expect(bytes == Data("still here".utf8))
    }

    // Too much at once

    /// `yes`, or worse: a machine that writes one byte at a time, each in a frame of its own.
    @Test(arguments: [4096, 1])
    func `a machine that floods waits until somebody reads`(size: Int) async throws {
        let frame = Visitor.frame(Data(repeating: UInt8(ascii: "y"), count: size))
        let portion = Data((0..<(65_536 / frame.count)).flatMap { _ in frame })
        let flood = Flood()
        let server = try await LocalConsole { machine in
            try await machine.accept()
            while await flood.isWanted {
                try await machine.send(portion)
                await flood.add(portion.count)
            }
            // Hanging up first could lose the end on its way.
            try await machine.send(Visitor.frame(Data("n".utf8)))
            try await machine.waitForGoodbye()
        }
        let line = try await server.client.terminal(of: Self.machine)
        // Nobody reads: at some point the network takes nothing more.
        var before = -1
        while await flood.sent != before {
            before = await flood.sent
            try await Task.sleep(for: .milliseconds(300))
        }
        #expect(before < 64 << 20)

        var count = 0
        for try await part in line.output {
            // Never more at once than what one look at the network gives.
            #expect(part.count <= 65_536)
            let isLast = part.last == UInt8(ascii: "n")
            let flow = isLast ? part.dropLast() : part
            #expect(flow.allSatisfy { $0 == UInt8(ascii: "y") })
            count += flow.count
            if isLast { break }
            if count > 1 << 20 { await flood.stop() }
        }
        #expect(await count == flood.sent / frame.count * size)
    }

    private actor Flood {
        private(set) var sent = 0
        private(set) var isWanted = true
        func add(_ count: Int) { sent += count }
        func stop() { isWanted = false }
    }

    // Secrets

    @Test func `neither the pass nor the socket shows what it holds`() async throws {
        let pass = try ConsolePass(Payload(data: #"{"port":5900,"ticket":"PVEVNC:hidden","password":"hidden","user":"root@pam!trame"}"#))
        let socket = try ProxmoxAPI(address: ServerAddress(parsing: "pve.test"), trust: .system, credential: .token(.sample))
            .webSocket(["vncwebsocket"], ["vncticket": "hidden"])
        for secretive in [pass, socket, SocketTerminal(socket)] as [Any] {
            var text = "\(secretive) \(String(reflecting: secretive))"
            dump(secretive, to: &text)
            #expect(!text.contains("hidden") && !text.contains(APIToken.sample.secret))
        }
    }
}

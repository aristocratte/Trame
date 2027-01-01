import Foundation
import Testing
@testable import ProxmoxKit

@Suite(.timeLimit(.minutes(1)))
struct TerminalLineTests {
    private static let machine = Machine.sample(.container)

    /// Everything until the line ends.
    private func all(of line: any TerminalLine) async throws -> String {
        var bytes = Data()
        for try await part in line.output { bytes += part }
        return String(decoding: bytes, as: UTF8.self)
    }

    @Test func `the greeting opens the terminal, and only what the machine says comes out`() async throws {
        let server = try await LocalConsole { try await $0.accept(saying: "\r\nweb login: ") }
        let line = try await server.client.terminal(of: Self.machine)
        #expect(try await all(of: line) == "\r\nweb login: ")
        try await server.machineIsDone()

        let requests = server.requests
        #expect(requests.map { $0.prefix { !$0.isNewline } } == [
            "GET /api2/extjs/nodes/pve/lxc/109/status/current HTTP/1.1",
            "POST /api2/extjs/nodes/pve/lxc/109/termproxy HTTP/1.1",
            "GET /api2/extjs/nodes/pve/lxc/109/vncwebsocket?port=5900&vncticket=PVEVNC%3A6B308956%3A%3Ac2lnbg%2B%2F%3D%3D HTTP/1.1",
        ])
        let opening = try #require(requests.last)
        #expect(opening.contains("\r\nAuthorization: \(APIToken.sample.authorizationHeader)\r\n"))
        #expect(opening.contains("\r\nHost: 127.0.0.1:\(server.address.port)\r\n"))
    }

    @Test func `the answer to the greeting can come in pieces, or with the first words of the machine`() async throws {
        let server = try await LocalConsole { machine in
            _ = try await machine.hearLine()
            for piece in ["O", "K", "login", ": "] { try await machine.say(piece) }
        }
        #expect(try await all(of: server.client.terminal(of: Self.machine)) == "login: ")
    }

    @Test func `what is typed is announced with its length in bytes`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            #expect(try await machine.hearText(7) == "0:3:ls\r")
            #expect(try await machine.hearText(15) == "0:10:é€😀\r")
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await line.type(Data("ls\r".utf8))
        // Nothing to say: Proxmox would take the next message for the end of this one.
        try await line.type(Data())
        try await line.type(Data("é€😀\r".utf8))
        try await server.machineIsDone()
    }

    @Test func `a new size is sent, unless there is no room for a terminal`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            #expect(try await machine.hearText(9) == "1:120:40:")
            #expect(try await machine.hearText(14) == "1:65535:65535:")
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await line.resize(columns: 120, rows: 40)
        try await line.resize(columns: 0, rows: 24)
        try await line.resize(columns: 80, rows: -1)
        try await line.resize(columns: 65_536, rows: .max)
        try await server.machineIsDone()
    }

    @Test func `a long text is announced once and cut into frames that Proxmox accepts`() async throws {
        let text = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let server = try await LocalConsole { machine in
            try await machine.accept()
            let before = await machine.frames
            #expect(try await machine.hearText(9) == "0:300000:")
            #expect(try await machine.hear(300_000) == text)
            #expect(await machine.frames - before == 5)
            #expect(try await machine.hearText(5) == "0:1:q")
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await line.type(text)
        try await line.type(Data("q".utf8))
        try await server.machineIsDone()
    }

    @Test func `texts typed at the same time do not mix`() async throws {
        let texts = (UInt8(ascii: "a")...UInt8(ascii: "h")).map { Data(repeating: $0, count: 100_000) }
        let server = try await LocalConsole { machine in
            try await machine.accept()
            for _ in texts {
                #expect(try await machine.hearText(9) == "0:100000:")
                let heard = try await machine.hear(100_000)
                #expect(texts.contains(heard))
            }
        }
        let line = try await server.client.terminal(of: Self.machine)
        try await withThrowingTaskGroup { group in
            for text in texts { group.addTask { try await line.type(text) } }
            try await group.waitForAll()
        }
        try await server.machineIsDone()
    }

    @Test func `a character cut in two by the network arrives whole`() async throws {
        let text = "déjà vu 😀 €"
        let server = try await LocalConsole { machine in
            try await machine.accept()
            for byte in text.utf8 { try await machine.say(Data([byte])) }
            // The frames themselves can be cut anywhere.
            for byte in Visitor.frame(Data(text.utf8)) { try await machine.send(Data([byte])) }
        }
        let line = try await server.client.terminal(of: Self.machine)
        var bytes = Data()
        for try await part in line.output {
            // A part that does not begin at 0 is a trap for whoever counts on it.
            #expect(part.startIndex == 0 && !part.isEmpty)
            bytes += part
        }
        #expect(String(data: bytes, encoding: .utf8) == text + text)
    }

    @Test func `a quiet line says every half minute that somebody is there`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.accept()
            for _ in 0..<2 {
                #expect(try await machine.hearText(1) == "2")
                try await machine.hearPing()
            }
            try await machine.say("still here")
        }
        let clock = ManualClock()
        let line = try await server.client.terminal(of: Self.machine, on: clock)
        #expect(await clock.nextNap() == .seconds(15))
        for _ in 0..<2 {
            #expect(await clock.nextNap() == .seconds(30))
            clock.advance(by: .seconds(30))
        }
        // The answers to the pings are not the machine's words.
        #expect(try await all(of: line) == "still here")
    }
}

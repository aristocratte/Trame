import Foundation
import Testing
@testable import ProxmoxKit

@Suite(.timeLimit(.minutes(1)))
struct ScreenLineTests {
    private static let machine = Machine.sample(.virtualMachine, id: 110)
    private static let version = "RFB 003.008\n"

    private static func pass(ticket: String, password: String?) -> StubServer.Reply {
        .data(#"{"port":5901,"ticket":"\#(ticket)","user":"root@pam!trame","cert":"-----BEGIN","upid":"UPID"\#(password.map { #","password":"\#($0)""# } ?? "")}"#)
    }

    @Test func `the bytes of VNC go through as they are, both ways`() async throws {
        let every = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        let server = try await LocalConsole(["vncproxy": Self.pass(ticket: "a+b1!`_x:\(LocalConsole.ticket)", password: "a+b1!`_x")]) { machine in
            try await machine.say(Self.version)
            #expect(try await machine.hearText(12) == Self.version)
            #expect(try await machine.hear(every.count) == every)
            for part in stride(from: 0, to: every.count, by: 50_000) { try await machine.say(Data(every[part..<part + 50_000])) }
        }
        let line = try await server.client.screen(of: Self.machine)
        #expect(line.password == "a+b1!`_x")

        try await line.send(Data(Self.version.utf8))
        try await line.send(every)
        var bytes = Data()
        for try await part in line.output { bytes += part }
        #expect(bytes == Data(Self.version.utf8) + every)
        try await server.machineIsDone()

        let requests = server.requests.map { $0.split(separator: "\r\n\r\n", omittingEmptySubsequences: false).map(String.init) }
        #expect(requests.map { $0[0].prefix { !$0.isNewline } } == [
            "GET /api2/extjs/nodes/pve/qemu/110/status/current HTTP/1.1",
            "POST /api2/extjs/nodes/pve/qemu/110/vncproxy HTTP/1.1",
            "GET /api2/extjs/nodes/pve/qemu/110/vncwebsocket?port=5901&vncticket=a%2Bb1%21%60_x%3APVEVNC%3A6B308956%3A%3Ac2lnbg%2B%2F%3D%3D HTTP/1.1",
        ])
        #expect(requests[1][1] == "websocket=1")
    }

    @Test func `before Proxmox made passwords, the ticket was one`() async throws {
        let server = try await LocalConsole(["vncproxy": Self.pass(ticket: LocalConsole.ticket, password: nil)]) { try await $0.say(Self.version) }
        // VNC reads no further than the eighth character.
        #expect(try await server.client.screen(of: Self.machine).password == "PVEVNC:6")
    }

    @Test func `a screen needs a virtual machine that is on, with a display`() async throws {
        let off = try await LocalConsole(["current": .data(#"{"status":"stopped"}"#)])
        await #expect(throws: ProxmoxError.rejected("The machine is off.")) { try await off.client.screen(of: Self.machine) }
        #expect(off.requests.count == 1)

        await #expect(throws: ProxmoxError.rejected("Only a virtual machine has a screen.")) { try await off.client.screen(of: .sample(.container)) }
        #expect(off.requests.count == 1)

        let blind = try await LocalConsole { _ in }
        await #expect(throws: ProxmoxError.rejected("This virtual machine has no screen to show.")) { try await blind.client.screen(of: Self.machine) }
    }

    @Test func `a still screen is kept open without a word in the conversation`() async throws {
        let server = try await LocalConsole { machine in
            try await machine.say(Self.version)
            try await machine.hearPing()
            #expect(await machine.frames == 0)
            try await machine.say("news")
        }
        let clock = ManualClock()
        let line = try await server.client.screen(of: Self.machine, on: clock)
        #expect(await clock.nextNap() == .seconds(15))
        #expect(await clock.nextNap() == .seconds(30))
        clock.advance(by: .seconds(30))
        var bytes = Data()
        for try await part in line.output { bytes += part }
        #expect(bytes == Data((Self.version + "news").utf8))
        try await server.machineIsDone()
    }

    @Test func `the password does not show in a description`() async throws {
        let server = try await LocalConsole(["vncproxy": Self.pass(ticket: "x", password: "hidden")]) { try await $0.say(Self.version) }
        let line = try await server.client.screen(of: Self.machine)
        var text = "\(line) \(String(reflecting: line))"
        dump(line, to: &text)
        #expect(!text.contains("hidden"))
    }
}

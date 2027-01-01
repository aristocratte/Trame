import CoreGraphics
import Foundation
import Testing
@testable import RemoteScreenKit

@MainActor @Suite(.timeLimit(.minutes(1))) struct GreetingTests {
    private let machine = TestMachine()
    private let screen = RemoteScreen()

    /// The end of a conversation that the test leads.
    private func end(password: String = "", of talk: (TestMachine) async throws -> Void) async throws -> RemoteScreen.State {
        let conversation = screen.start(with: machine, password: password)
        try await talk(machine)
        await conversation.value
        return screen.state
    }

    @Test(arguments: [("003.003", "003.003"), ("003.005", "003.003"), ("003.007", "003.007"), ("003.008", "003.008"), ("003.889", "003.008"), ("005.000", "003.008")])
    func `speaks the latest version both know`(theirs: String, ours: String) async throws {
        _ = try await end { machine in
            machine.say(Array("RFB \(theirs)\n".utf8))
            try await machine.expect(Array("RFB \(ours)\n".utf8))
            machine.hangUp()
        }
    }

    @Test(arguments: ["003.003", "003.007", "003.008"])
    func `goes in without a password when none is asked`(version: String) async throws {
        let end = try await end { machine in
            machine.say(Array("RFB \(version)\n".utf8))
            try await machine.expect(Array("RFB \(version)\n".utf8))
            machine.say(version == "003.003" ? UInt32(1).wire : [2, 30, 1])
            if version != "003.003" { try await machine.expect([1]) }
            if version == "003.008" { machine.say(UInt32(0).wire) }
            try await machine.expect([1])
            machine.say(Speech.size(width: 720, height: 400))
            try await machine.expect(ClientMessage.pixelFormat.bytes)
            machine.hangUp()
        }
        #expect(end == .ended(nil))
        #expect(screen.size == CGSize(width: 720, height: 400))
    }

    @Test(arguments: [
        ("essai", "17f225dcca35d2dd09c10a44c21ab863"),
        // Only eight characters count.
        ("huitlettres", "55333a0bd59551cecc07bb14e83df54c"), ("huitlett", "55333a0bd59551cecc07bb14e83df54c"),
        ("clé", "79be828964278dfdeec55b8c5bd559cc"), ("", "491e890de9ace932838a49792f2213f3"),
    ])
    func `answers a challenge as another DES does`(password: String, answer: String) {
        #expect(passwordAnswer(password, to: Array(0..<16)).map { String(format: "%02x", $0) }.joined() == answer)
    }

    @Test(arguments: ["003.003", "003.007", "003.008"])
    func `gives the password when it is asked`(version: String) async throws {
        let end = try await end(password: "essai") { machine in
            machine.say(Array("RFB \(version)\n".utf8))
            try await machine.expect(Array("RFB \(version)\n".utf8))
            machine.say(version == "003.003" ? UInt32(2).wire : [1, 2])
            if version != "003.003" { try await machine.expect([2]) }
            machine.say(Array(0..<16))
            try await machine.expect(passwordAnswer("essai", to: Array(0..<16)))
            machine.say(UInt32(0).wire)
            try await machine.expect([1])
            machine.say(Speech.size(width: 64, height: 48))
            try await machine.expect(ClientMessage.pixelFormat.bytes)
            machine.hangUp()
        }
        #expect(end == .ended(nil))
    }

    @Test(arguments: [("003.003", ""), ("003.007", ""), ("003.008", "Authentication failed\0")])
    func `says that the password is wrong, with the words of the machine`(version: String, words: String) async throws {
        let end = try await end(password: "faux") { machine in
            machine.say(Array("RFB \(version)\n".utf8) + (version == "003.003" ? UInt32(2).wire : [1, 2]) + Array(0..<16) + UInt32(1).wire)
            if version == "003.008" { machine.say(Speech.words(words)) }
            machine.hangUp()
        }
        #expect(end == .ended(Fault.refused(words.replacingOccurrences(of: "\0", with: "")).reason))
    }

    @Test(arguments: ["003.003", "003.008"])
    func `says why the machine lets nobody in`(version: String) async throws {
        let end = try await end { machine in
            machine.say(Array("RFB \(version)\n".utf8) + (version == "003.003" ? UInt32(0).wire : [0]) + Speech.words("Too many connections"))
        }
        #expect(end == .ended("La machine a refusé d’ouvrir son écran\u{00A0}: Too many connections"))
    }

    @Test func `a refusal whose words make no sense is still a refusal`() async throws {
        #expect(try await end { $0.say(Speech.version + [0, 255, 255, 255, 255]) } == .ended("La machine a refusé d’ouvrir son écran."))
    }

    @Test func `knows two ways of signing in`() async throws {
        let end = try await end { $0.say(Speech.version + [2, 19, 30]) }
        #expect(end == .ended("La machine demande une identification inconnue (type 19, 30)."))
    }

    @Test(arguments: ["HTTP/1.1 401 Unauthorized\r\n\r\n", "RFB 002.000\n", "RFB 003.00x\n", String(repeating: "\0", count: 12)])
    func `something else than a screen`(words: String) async throws {
        #expect(try await end { $0.say(Array(words.utf8)) } == .ended(Fault.notAScreen.reason))
    }

    @Test func `hangs up before it is open`() async throws {
        #expect(try await end { $0.say(Array(Speech.version.prefix(7))); $0.hangUp() } == .ended(Fault.hungUpEarly.reason))
    }

    @Test func `a line that breaks says why`() async throws {
        let broken = Fault(reason: "Le serveur ne répond pas.")
        let end = try await end { machine in
            try await machine.letIn()
            machine.breakLine(broken)
        }
        #expect(end == .ended("Le serveur ne répond pas."))
    }

    @Test func `a machine that hangs up is no error, even if it was being spoken to`() async throws {
        machine.say(Speech.opening(width: 64, height: 48))
        machine.hangUp()
        await screen.run(output: machine.output, password: "") { _ in throw URLError(.networkConnectionLost) }
        #expect(screen.state == .ended(nil))
    }

    @Test func `ends when nobody wants it any more`() async throws {
        let conversation = screen.start(with: machine)
        try await machine.letIn()
        conversation.cancel()
        await conversation.value
        #expect(screen.state == .ended(nil))
    }
}

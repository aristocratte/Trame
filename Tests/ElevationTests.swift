import ProxmoxKit
import Testing
@testable import Trame

/// Root's way in. A ticket cannot be made up here, so what lets him in is played by the package's own sign-in tests.
@MainActor
struct ElevationTests {
    @Test func `the refusal stands at once when nobody can be asked`() async {
        let gate = RootGate()
        #expect(await gate.pass(for: "only root can set 'affinity' config") == nil)
        #expect(gate.question == nil)
    }

    @Test func `what was refused together is asked once, and answered together`() async {
        let gate = RootGate { _ throws(ProxmoxError) in throw .signInRefused }
        async let first = gate.pass(for: "only root can set 'affinity' config")
        async let second = gate.pass(for: "only root can set 'args' config")
        while gate.question == nil { await Task.yield() }
        let question = gate.question?.id
        for _ in 0..<20 { await Task.yield() }
        #expect(gate.question?.id == question)
        gate.giveUp()
        #expect(await first == nil)
        #expect(await second == nil)
        #expect(gate.question == nil)
    }

    @Test func `a wrong password leaves the question open`() async {
        let gate = RootGate { password throws(ProxmoxError) in
            #expect(password == "faux")
            throw .signInRefused
        }
        async let answer = gate.pass(for: "only root can set 'affinity' config")
        while gate.question == nil { await Task.yield() }
        await #expect(throws: ProxmoxError.signInRefused) { try await gate.open(with: "faux") }
        #expect(gate.question != nil)
        #expect(!gate.isOpen)
        gate.giveUp()
        #expect(await answer == nil)
    }
}

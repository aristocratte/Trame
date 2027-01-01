import Testing
@testable import ProxmoxKit

struct TaskOutcomeTests {
    private static let upid = "UPID:pve:0029A489:0F29D5D6:6B308956:vzstart:109:root@pam!trame:"
    private static let line = "GET /nodes/pve/tasks/\(upid)/status"
    private static let running = StubServer.Reply.data(#"{"status":"running","upid":"\#(upid)"}"#)

    private static func stopped(_ exitStatus: String) -> StubServer.Reply {
        .data(#"{"status":"stopped","exitstatus":"\#(exitStatus)","upid":"\#(upid)"}"#)
    }

    private func outcome(_ replies: StubServer.Reply...) async throws -> (outcome: TaskOutcome, server: StubServer) {
        let server = try StubServer([Self.line: replies])
        return (try await server.client.outcome(of: TaskID(parsing: Self.upid)), server)
    }

    @Test(arguments: [
        ("OK", TaskOutcome.succeeded),
        ("WARNINGS: 2", .succeeded),
        ("unexpected status", .cutShort),
        ("unable to read tail (got 0 bytes)", .cutShort),
        ("command 'lxc-start' failed: exit code 1", .failed("command 'lxc-start' failed: exit code 1")),
    ])
    func `reads how the job ended`(exitStatus: String, expected: TaskOutcome) async throws {
        #expect(try await outcome(Self.stopped(exitStatus)).outcome == expected)
    }

    @Test func `waits for the end`() async throws {
        let (outcome, server) = try await outcome(Self.running, Self.running, Self.stopped("OK"))
        #expect(outcome == .succeeded)
        #expect(server.requests.count == 3)
        #expect(server.requests.first?.line == "GET /nodes/pve/tasks/UPID%3Apve%3A0029A489%3A0F29D5D6%3A6B308956%3Avzstart%3A109%3Aroot%40pam%21trame%3A/status")
    }

    @Test func `a network that hiccups does not lose the job`() async throws {
        let (outcome, server) = try await outcome(Self.running, .failure(.networkConnectionLost), .failure(.timedOut), Self.stopped("OK"))
        #expect(outcome == .succeeded)
        #expect(server.requests.count == 4)
    }

    @Test func `a network that stays down is reported`() async throws {
        let server = try StubServer(Self.line, .failure(.cannotConnectToHost))
        let error = await #expect(throws: ProxmoxError.self) { try await server.client.outcome(of: TaskID(parsing: Self.upid)) }
        guard case .unreachable = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
        #expect(server.requests.count == 4)
    }

    @Test func `a refusal is not retried`() async throws {
        let server = try StubServer(Self.line, .refusal(status: 403, message: "Permission check failed"))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed")) {
            try await server.client.outcome(of: TaskID(parsing: Self.upid))
        }
        #expect(server.requests.count == 1)
    }

    @Test func `waiting can be cancelled`() async throws {
        let server = try StubServer(Self.line, Self.running)
        let wait = Task { try await server.client.outcome(of: TaskID(parsing: Self.upid)) }
        try await Task.sleep(for: .milliseconds(100))
        wait.cancel()
        await #expect(throws: ProxmoxError.cancelled) { try await wait.value }
    }

    @Test func `a job is ended before it is over`() async throws {
        let server = try StubServer("DELETE /nodes/pve/tasks/\(Self.upid)", .data("null"))
        try await server.client.interrupt(TaskID(parsing: Self.upid))
        #expect(server.requests.map(\.line) == ["DELETE /nodes/pve/tasks/\(Self.upid.percentEncoded)"])
    }
}

import Foundation
import Testing
@testable import ProxmoxKit

/// Every call goes through the same path, so one call is enough to check how failures come out.
struct ErrorMappingTests {
    private func failure(_ reply: StubServer.Reply) async throws -> ProxmoxError? {
        let server = try StubServer("GET /cluster/resources", reply)
        return await #expect(throws: ProxmoxError.self) { try await server.client.snapshot() }
    }

    @Test func `a refusal carries Proxmox's own message`() async throws {
        #expect(try await failure(.refusal(status: 500, message: #"CT is locked (backup)\n"#)) == .rejected("CT is locked (backup)"))
        #expect(try await failure(.refusal(status: 403, message: #"Permission check failed (/vms/109, VM.PowerMgmt)\n"#))
            == .forbidden("Permission check failed (/vms/109, VM.PowerMgmt)"))
        #expect(try await failure(.refusal(status: 501, message: "")) == .rejected("Proxmox gave no reason."))
    }

    @Test func `the parameters at fault follow the message`() async throws {
        let reply = StubServer.Reply.refusal(
            status: 400,
            message: #"Parameter verification failed.\n"#,
            errors: #"{"onboot":"type check ('boolean') failed - got '7'\n","memory":"value must have a minimum value of 16\n"}"#
        )
        #expect(try await failure(reply) == .rejected("""
        Parameter verification failed.
        memory: value must have a minimum value of 16
        onboot: type check ('boolean') failed - got '7'
        """))
    }

    @Test func `a refused token or password is a sign-in problem`() async throws {
        #expect(try await failure(.http(401, "")) == .signInRefused)
        #expect(try await failure(.refusal(status: 401, message: #"authentication failure\n"#)) == .signInRefused)
    }

    @Test func `answers that are not Proxmox's`() async throws {
        #expect(try await failure(.http(200, "<html>Router</html>")) == .notProxmox)
        #expect(try await failure(.http(200, #"{"data":[]}"#)) == .notProxmox)
        #expect(try await failure(.http(200, "[]")) == .notProxmox)
        #expect(try await failure(.http(404, "")) == .notProxmox)
    }

    @Test func `failures that never reached the API itself`() async throws {
        #expect(try await failure(.http(502, "<html>Bad Gateway</html>")) == .unreachable("HTTP 502"))
        #expect(try await failure(.http(595, "")) == .rejected("The node does not answer (HTTP 595)."))
        #expect(try await failure(.http(501, "")) == .rejected("HTTP 501"))
    }

    @Test(arguments: [URLError.Code.cannotConnectToHost, .timedOut, .cannotFindHost, .notConnectedToInternet, .networkConnectionLost])
    func `no answer at all`(code: URLError.Code) async throws {
        guard case .unreachable(let reason) = try await failure(.failure(code)) else {
            Issue.record("expected .unreachable")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test func `a cancelled call says so`() async throws {
        let server = try StubServer("GET /cluster/resources", .silence)
        let call = Task { try await server.client.snapshot() }
        try await Task.sleep(for: .milliseconds(100))
        call.cancel()
        await #expect(throws: ProxmoxError.cancelled) { try await call.value }
    }

    @Test func `a token signs every call and nothing else is added`() async throws {
        let server = try StubServer("GET /cluster/resources", .data("[]"))
        _ = try await server.client.snapshot()
        let request = try #require(server.requests.first)
        #expect(request.headers["Authorization"] == "PVEAPIToken=root@pam!trame=\(APIToken.sample.secret)")
        #expect(request.headers["Cookie"] == nil)
        #expect(request.headers["CSRFPreventionToken"] == nil)
        #expect(request.body.isEmpty)
    }
}

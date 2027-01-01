import Testing
@testable import ProxmoxKit

struct HostShellTests {
    @Test func `the shell of a host is never asked for as a token`() async throws {
        let server = try StubServer([:])
        await #expect(throws: ProxmoxError.rootOnly("The shell of pve is only open to root.")) { _ = try await server.client.shell(of: "pve") }
        #expect(server.requests.isEmpty)
    }
}

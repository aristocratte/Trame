import Testing
@testable import ProxmoxKit

struct TokenRemovalTests {
    @Test func `a token can delete itself`() async throws {
        let server = try StubServer("DELETE /access/users/root@pam/token/trame", .data("null"))
        try await server.client.delete(token: APIToken.sample.id)

        let request = try #require(server.requests.first)
        #expect(server.requests.count == 1)
        #expect(request.line == "DELETE /access/users/root%40pam/token/trame")
        #expect(request.headers["Authorization"] == APIToken.sample.authorizationHeader)
    }

    @Test func `the account of a directory keeps the @ of its name`() async throws {
        let server = try StubServer("DELETE /access/users/jean@example.com@ldap/token/trame-mac", .data("null"))
        try await server.client.delete(token: "jean@example.com@ldap!trame-mac")
        #expect(server.requests.map(\.line) == ["DELETE /access/users/jean%40example.com%40ldap/token/trame-mac"])
    }

    @Test func `a server that keeps the tokens of root to root says so`() async throws {
        let server = try StubServer("DELETE /access/users/root@pam/token/trame", .refusal(status: 403, message: "Permission check failed"))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed")) { try await server.client.delete(token: "root@pam!trame") }
    }

    @Test func `nothing is sent for something that is not a token`() async throws {
        let server = try StubServer([:])
        await #expect(throws: ProxmoxError.self) { try await server.client.delete(token: "root@pam") }
        #expect(server.requests.isEmpty)
    }
}

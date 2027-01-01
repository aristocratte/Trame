import Foundation
import Synchronization
import Testing
@testable import ProxmoxKit

struct AccountSecretsTests {
    private static let camille = UserID(name: "camille", realm: "pve")
    private static let made = StubServer.Reply.data(#"{"full-tokenid":"camille@pve!ci","value":"0b0b1c5e-7c7e-4f0a-9d43-2f6f8e1f4a11","info":{"privsep":"1"}}"#)
    private static let line = "/access/users/camille@pve/token/ci"
    private static let grants = ["/vms", "/storage"].map { AccessGrant(path: $0, holder: .token("camille@pve!ci"), role: "PVEAuditor", reachesBelow: true) }
    private let token = AccountToken("ci", isUnrestricted: false)

    @Test func `the secret of a new token is told once, and never by accident`() async throws {
        let server = try StubServer("POST \(Self.line)", Self.made)
        let created = try await server.client.create(token, for: Self.camille)
        #expect(created.id == "camille@pve!ci" && created.secret.hasPrefix("0b0b1c5e"))
        #expect(!"\(created)".contains("0b0b1c5e") && !String(reflecting: created).contains("0b0b1c5e"))
    }

    @Test func `a recent server changes the secret in place`() async throws {
        let server = try StubServer("PUT \(Self.line)", Self.made)
        #expect(try await server.client.renew(token, of: Self.camille, holding: Self.grants).lost.isEmpty)
        #expect(server.requests.map(\.body) == ["regenerate=1"])
    }

    /// Proxmox forgets what a token was granted as soon as it is gone.
    @Test func `an older one makes it again, with what it had`() async throws {
        let server = try StubServer([
            "PUT \(Self.line)": [.refusal(status: 400, message: "Parameter verification failed.", errors: #"{"regenerate":"property is not defined in schema and the schema does not allow additional properties"}"#)],
            "DELETE \(Self.line)": [.data("null")], "POST \(Self.line)": [Self.made], "PUT /access/acl": [.data("null"), .refusal(status: 500, message: "got lock request timeout")],
        ])
        let renewed = try await server.client.renew(token, of: Self.camille, holding: Self.grants)
        #expect(renewed.token.id == "camille@pve!ci" && renewed.lost == [Self.grants[1]])
        #expect(server.requests.map { $0.line.prefix { $0 != " " } } == ["PUT", "DELETE", "POST", "PUT", "PUT"])
    }

    @Test func `another refusal leaves the token alone`() async throws {
        let server = try StubServer("PUT \(Self.line)", .refusal(status: 403, message: "Permission check failed"))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed")) { _ = try await server.client.renew(token, of: Self.camille, holding: []) }
        #expect(server.requests.count == 1)
    }

    /// No token may: it would be asked in vain.
    @Test func `a password is changed by root himself`() async throws {
        let server = try StubServer("PUT /access/password", .data("null"))
        let password = try #require(NewPassword("correct cheval"))
        await #expect(throws: ProxmoxError.self) { try await server.client.set(password, of: Self.camille) }
        #expect(server.requests.isEmpty)
        let root = SignIn.Session(user: .root, ticket: "PVE:root@pam:1", csrfToken: "1:x")
        try await server.client(rootPass: { _ in root }).set(password, of: Self.camille)
        #expect(server.requests.map(\.body) == ["userid=camille%40pve&password=correct%20cheval"])
        #expect(server.requests.first?.headers["CSRFPreventionToken"] == "1:x")
        #expect(NewPassword("court") == nil && !"\(password)".contains("cheval"))
    }
}

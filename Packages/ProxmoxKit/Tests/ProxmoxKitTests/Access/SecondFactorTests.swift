import Foundation
import Testing
@testable import ProxmoxKit

struct SecondFactorTests {
    private static let camille = UserID(name: "camille", realm: "pve")

    @Test func `who has a second factor, and who is locked out by it`() async throws {
        let server = try StubServer("GET /access/tfa", .data(#"""
        [{"userid":"root@pam","entries":[]},
         {"userid":"camille@pve","totp-locked":1,"entries":[{"id":"totp:3f2a","type":"totp","description":"Téléphone","created":1798700000,"enable":1},{"id":"recovery","type":"recovery","description":"","created":1798700000},{"id":"x","type":"demain","created":1}]}]
        """#))
        let guarded = try await server.client.guardedAccounts()
        #expect(guarded.map(\.id) == [Self.camille])
        #expect(guarded[0].factors.map(\.kind) == [.codes, .recovery] && guarded[0].isLocked())
        #expect(!GuardedAccount(.root, factors: [], lockedUntil: Date(timeIntervalSince1970: 10)).isLocked())
    }

    @Test func `a token may unlock, only root may remove and add`() async throws {
        let server = try StubServer(["PUT /access/users/camille@pve/unlock-tfa": [.data("1")], "DELETE /access/tfa/camille@pve/totp:3f2a": [.data("null")], "POST /access/tfa/camille@pve": [.data(#"{"id":"recovery","recovery":["1a2b-3c4d","5e6f-7a8b"]}"#)]])
        let factor = SecondFactor(id: "totp:3f2a", kind: .codes)
        try await server.client.unlockFactors(of: Self.camille)
        await #expect(throws: ProxmoxError.self) { try await server.client.remove(factor, of: Self.camille) }
        #expect(server.requests.count == 1)
        let root = server.client(rootPass: { _ in SignIn.Session(user: .root, ticket: "PVE:root@pam:1", csrfToken: "1:x") })
        try await root.remove(factor, of: Self.camille)
        #expect(try await root.makeRecoveryCodes(for: Self.camille) == ["1a2b-3c4d", "5e6f-7a8b"])
    }

    @Test func `a seed is new each time, and never told by accident`() {
        let seed = CodeSeed()
        #expect(seed.secret.count == 32 && seed.secret != CodeSeed().secret)
        #expect(!"\(seed)".contains(seed.secret))
        #expect(seed.link(for: Self.camille, on: "chez moi") == "otpauth://totp/chez%20moi:camille%40pve?secret=\(seed.secret)&issuer=chez%20moi&algorithm=SHA1&digits=6&period=30")
    }
}

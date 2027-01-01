import Testing
@testable import ProxmoxKit

struct APITokenTests {
    private static let secret = "0b0b1c5e-7c7e-4f0a-9d43-2f6f8e1f4a11"

    @Test(arguments: [
        ("root@pam!trame", secret),
        ("  root@pam!trame \n", " \(secret)\n"),
        ("root@pam!trame=\(secret)", ""),
        ("PVEAPIToken=root@pam!trame=\(secret)", "  "),
        ("PVEAPIToken=root@pam!trame", secret),
    ])
    func `reads a token however it was pasted`(id: String, pastedSecret: String) throws {
        let token = try APIToken(id: id, secret: pastedSecret)
        #expect(token.id == "root@pam!trame")
        #expect(token.secret == Self.secret)
        #expect(token.authorizationHeader == "PVEAPIToken=root@pam!trame=\(Self.secret)")
    }

    @Test(arguments: ["jean@example.com@ldap!lab-1", "a.b@pve!x", "root@pam!trame_2"])
    func `accepts every form of account and name`(id: String) throws {
        #expect(try APIToken(id: id, secret: Self.secret).id == id)
    }

    @Test(arguments: ["", "root", "root@pam", "root!trame", "@pam!trame", "root@pam!", "root@pam!tra me", "ro ot@pam!trame", "root@pam!trame=\(secret)"])
    func `refuses an id that is not user, realm and name`(id: String) {
        #expect(throws: APIToken.ParsingError.malformedID) { try APIToken(id: id, secret: Self.secret) }
    }

    @Test(arguments: ["", "secret", "0b0b1c5e-7c7e-4f0a-9d43", "\(secret)\r\nX-Injected: 1"])
    func `refuses a secret that is not a UUID`(secret: String) {
        #expect(throws: APIToken.ParsingError.malformedSecret) { try APIToken(id: "root@pam!trame", secret: secret) }
    }
}

import Testing
@testable import ProxmoxKit

struct ConcealedTests {
    /// Every way a value ends up in a text.
    private func texts(of value: Any) -> String {
        var dumped = ""
        dump(value, to: &dumped)
        return "\(value) \(String(describing: value)) \(String(reflecting: value)) \(dumped)"
    }

    @Test func `the secret of a token never shows`() throws {
        let token = APIToken.sample
        let server = try StubServer([:])
        for value in [token, [token], Optional(token) as Any, Credential.token(token), server.client] as [Any] {
            #expect(!texts(of: value).contains(token.secret))
        }
        #expect("\(token)" == "root@pam!trame")
    }

    @Test func `the ticket of a session never shows, nor the one of a code`() {
        let user = UserID(name: "root", realm: "pam")
        let session = SignIn.Session(user: user, ticket: "PVE:ticket", csrfToken: "csrf-token")
        let challenge = SignIn.CodeChallenge(user: user, ticket: "PVE:ticket")
        for value in [session, challenge, SignIn.Step.ready(session), SignIn.Step.codeRequired(challenge), Credential.session(session)] as [Any] {
            #expect(!texts(of: value).contains("PVE:ticket"))
            #expect(!texts(of: value).contains("csrf-token"))
        }
        #expect("\(session)" == "root@pam")
    }
}

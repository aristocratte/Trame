import Testing
@testable import ProxmoxKit

struct SignInTests {
    private static let root = UserID(name: "root", realm: "pam")
    private static let signedIn = StubServer.Reply.data(
        #"{"ticket":"PVE:root@pam:6B308956::c2lnbg+/=","CSRFPreventionToken":"6B308956:csrf","username":"root@pam","cap":{}}"#
    )
    private static let codeWanted = StubServer.Reply.data(
        #"{"NeedTFA":1,"ticket":"PVE:!tfa!%7B%22totp%22%3Atrue%7D:6B308956::c2lnbg==","CSRFPreventionToken":"6B308956:csrf","username":"root@pam"}"#
    )
    private static let created = StubServer.Reply.data(
        #"{"full-tokenid":"root@pam!trame","value":"0b0b1c5e-7c7e-4f0a-9d43-2f6f8e1f4a11","info":{"privsep":"0"}}"#
    )

    private func session(on server: StubServer) async throws -> SignIn.Session {
        guard case .ready(let session) = try await server.signIn.begin(user: Self.root, password: "secret") else {
            throw ProxmoxError.signInRefused
        }
        return session
    }

    @Test func `a password opens a session`() async throws {
        let server = try StubServer("POST /access/ticket", Self.signedIn)
        let session = try await session(on: server)
        #expect(session.user == Self.root)
        #expect(session.ticket == "PVE:root@pam:6B308956::c2lnbg+/=")
        #expect(session.csrfToken == "6B308956:csrf")
    }

    @Test func `a password travels in the body, fully escaped`() async throws {
        let server = try StubServer("POST /access/ticket", Self.signedIn)
        _ = try await server.signIn.begin(user: Self.root, password: "p+ä&=% x")
        let request = try #require(server.requests.first)
        #expect(request.line == "POST /access/ticket")
        #expect(request.query == nil)
        #expect(request.headers["Content-Type"] == "application/x-www-form-urlencoded")
        #expect(request.body == "username=root%40pam&password=p%2B%C3%A4%26%3D%25%20x")
        #expect(request.headers["Authorization"] == nil)
    }

    @Test func `a wrong password is refused`() async throws {
        let server = try StubServer("POST /access/ticket", .refusal(status: 401, message: #"authentication failure\n"#))
        await #expect(throws: ProxmoxError.signInRefused) { try await server.signIn.begin(user: Self.root, password: "no") }
    }

    @Test func `two-factor asks for a code, then opens the session`() async throws {
        let server = try StubServer(["POST /access/ticket": [Self.codeWanted, Self.signedIn]])
        guard case .codeRequired(let challenge) = try await server.signIn.begin(user: Self.root, password: "secret") else {
            Issue.record("expected a code to be required")
            return
        }
        let session = try await server.signIn.confirm(challenge, code: "123 456")
        #expect(session.user == Self.root)
        #expect(server.requests.last?.body == "username=root%40pam"
            + "&tfa-challenge=PVE%3A%21tfa%21%257B%2522totp%2522%253Atrue%257D%3A6B308956%3A%3Ac2lnbg%3D%3D"
            + "&password=totp%3A123456")
    }

    @Test func `a wrong code is refused`() async throws {
        let refusal = StubServer.Reply.refusal(status: 401, message: #"authentication failure\n"#)
        let server = try StubServer(["POST /access/ticket": [Self.codeWanted, refusal]])
        guard case .codeRequired(let challenge) = try await server.signIn.begin(user: Self.root, password: "secret") else {
            Issue.record("expected a code to be required")
            return
        }
        await #expect(throws: ProxmoxError.signInRefused) { try await server.signIn.confirm(challenge, code: "000000") }
    }

    @Test func `a new token is created with the rights of its user`() async throws {
        let server = try StubServer([
            "POST /access/ticket": [Self.signedIn],
            "GET /access/users/root@pam/token": [.data(#"[{"tokenid":"trame-old","privsep":0}]"#)],
            "POST /access/users/root@pam/token/trame": [Self.created],
        ])
        let session = try await session(on: server)
        let token = try await server.signIn.createToken(named: "trame", comment: "Trame on Mac & co", in: session)

        #expect(token == .sample)
        #expect(server.requests.dropFirst().map(\.line) == [
            "GET /access/users/root%40pam/token",
            "POST /access/users/root%40pam/token/trame",
        ])
        let creation = try #require(server.requests.last)
        #expect(creation.body == "privsep=0&comment=Trame%20on%20Mac%20%26%20co")
        #expect(creation.headers["Cookie"] == "PVEAuthCookie=PVE%3Aroot%40pam%3A6B308956%3A%3Ac2lnbg%2B%2F%3D")
        #expect(creation.headers["CSRFPreventionToken"] == "6B308956:csrf")
        // Reading needs no protection against forgery.
        #expect(server.requests[1].headers["CSRFPreventionToken"] == nil)
    }

    @Test func `a token of the same name is replaced`() async throws {
        let server = try StubServer([
            "POST /access/ticket": [Self.signedIn],
            "GET /access/users/root@pam/token": [.data(#"[{"tokenid":"other"},{"tokenid":"trame"}]"#)],
            "DELETE /access/users/root@pam/token/trame": [.data("null")],
            "POST /access/users/root@pam/token/trame": [Self.created],
        ])
        let session = try await session(on: server)
        #expect(try await server.signIn.createToken(named: "trame", comment: "", in: session) == .sample)
        #expect(server.requests.dropFirst().map(\.line) == [
            "GET /access/users/root%40pam/token",
            "DELETE /access/users/root%40pam/token/trame",
            "POST /access/users/root%40pam/token/trame",
        ])
        #expect(server.requests[2].headers["CSRFPreventionToken"] == "6B308956:csrf")
    }

    @Test func `an account of a directory keeps the @ of its name`() async throws {
        let server = try StubServer("POST /access/ticket", .data(
            #"{"ticket":"PVE:x","CSRFPreventionToken":"y","username":"jean@example.com@ldap"}"#
        ))
        #expect(try await session(on: server).user == UserID(name: "jean@example.com", realm: "ldap"))
    }
}

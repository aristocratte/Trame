import Foundation

/// Turns a password into an API token, so the password never has to be stored.
public struct SignIn: Sendable {
    let api: ProxmoxAPI

    public struct Session: Sendable {
        let user: UserID
        let ticket: String
        let csrfToken: String
    }

    public struct CodeChallenge: Sendable {
        let user: UserID
        let ticket: String
    }

    public enum Step: Sendable {
        case ready(Session)
        case codeRequired(CodeChallenge)
    }
}

extension SignIn {
    public init(address: ServerAddress, trust: ServerTrust) {
        self.init(api: ProxmoxAPI(address: address, trust: trust))
    }

    public func begin(user: UserID, password: String) async throws(ProxmoxError) -> Step {
        let answer = try await api.call(.post, ["access", "ticket"], [
            "username": "\(user)",
            "password": password,
        ])
        if try answer["NeedTFA"].decodeIfPresent() ?? false {
            return .codeRequired(CodeChallenge(user: try answer["username"].decode(), ticket: try answer["ticket"].decode()))
        }
        return .ready(try Session(answer))
    }

    public func confirm(_ challenge: CodeChallenge, code: String) async throws(ProxmoxError) -> Session {
        // Authenticator apps show `123 456`.
        let digits = code.filter { !$0.isWhitespace }
        return try Session(await api.call(.post, ["access", "ticket"], [
            "username": "\(challenge.user)",
            "tfa-challenge": challenge.ticket,
            "password": "totp:\(digits)",
        ]))
    }

    /// Creates a token with the rights of the signed-in user. A token of the same name is replaced.
    public func createToken(named name: String, comment: String, in session: Session) async throws(ProxmoxError) -> APIToken {
        let api = api.acting(as: .session(session))
        let tokens = ["access", "users", "\(session.user)", "token"]

        // Proxmox shows a secret only once, so a token that already exists cannot be reused.
        let existing = try await api.call(.get, tokens).elements().map { token throws(ProxmoxError) -> String in
            try token["tokenid"].decode()
        }
        if existing.contains(name) {
            try await api.call(.delete, tokens + [name])
        }

        let created = try await api.call(.post, tokens + [name], ["privsep": "0", "comment": comment])
        let id: String = try created["full-tokenid"].decode()
        let secret: String = try created["value"].decode()
        do {
            return try APIToken(id: id, secret: secret)
        } catch {
            throw .unexpectedResponse("\(created.path): not a usable token")
        }
    }
}

extension SignIn.Session {
    fileprivate init(_ answer: Payload) throws(ProxmoxError) {
        user = try answer["username"].decode()
        ticket = try answer["ticket"].decode()
        csrfToken = try answer["CSRFPreventionToken"].decode()
    }
}

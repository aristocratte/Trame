import Foundation

/// What somebody will type to enter. It is sent once, and kept nowhere.
public struct NewPassword: Hashable, Sendable, Concealed {
    let text: String

    /// What Proxmox takes.
    public static let lengths = 8...64

    /// `nil` when it is too short, or too long.
    public init?(_ text: String) {
        guard Self.lengths.contains(text.count) else { return nil }
        self.text = text
    }

    public var description: String { "a password" }
}

extension ProxmoxClient {
    /// Of an account that Proxmox, or the Linux under it, keeps itself.
    public func set(_ password: NewPassword, of user: UserID) async throws(ProxmoxError) {
        try await callAsRoot(.put, ["access", "password"], ["userid": "\(user)", "password": password.text])
    }

    /// The only time its secret is told.
    public func create(_ token: AccountToken, for user: UserID) async throws(ProxmoxError) -> APIToken {
        try APIToken(created: await api.call(.post, ["access", "users", "\(user)", "token", token.name], token.parameters))
    }

    /// Another secret for the same token: whoever has the old one is out. What it may do stays.
    ///
    /// - Parameter grants: its own. A server that cannot do it in one go makes another token of the same name, and gives them again.
    /// - Returns: what could not be given again, too: the secret is there all the same, and is not told twice.
    public func renew(_ token: AccountToken, of user: UserID, holding grants: [AccessGrant]) async throws(ProxmoxError) -> (token: APIToken, lost: [AccessGrant]) {
        do {
            return (try APIToken(created: await api.call(.put, ["access", "users", "\(user)", "token", token.name], ["regenerate": "1"])), [])
        } catch .rejected(let reason) where reason.contains("regenerate") {
            // Before 9.1. Nothing has been done yet.
            try await change(.removeToken(token.id, of: user))
            let created = try await create(token, for: user)
            var lost: [AccessGrant] = []
            for grant in grants { do { try await give(grant) } catch { lost.append(grant) } }
            return (created, lost)
        }
    }

    /// Proxmox closes a few calls to every token, « not available with API token, need proper ticket ». Root goes himself, and is not asked for his password again there.
    @discardableResult
    func callAsRoot(_ method: ProxmoxAPI.Method, _ path: [String], _ parameters: Parameters = [:]) async throws(ProxmoxError) -> Payload {
        try await api.actingAsRoot(for: "/\(path.joined(separator: "/")): not available with API token, need proper ticket").call(method, path, parameters)
    }
}

extension APIToken {
    fileprivate init(created: Payload) throws(ProxmoxError) {
        let (id, secret): (String, String) = (try created["full-tokenid"].decode(), try created["value"].decode())
        do { try self.init(id: id, secret: secret) } catch { throw .unexpectedResponse("\(created.path): not a usable token") }
    }
}

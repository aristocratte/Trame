import Foundation
import ProxmoxKit

/// A server the app knows: where it is, how to recognise it, and which token opens it. The secret of that token is in the Keychain and nowhere else.
nonisolated struct SavedServer: Identifiable, Hashable, Sendable {
    /// Stays the same when the server is renamed or moves. Never holds a `/`: a place is written `server/machine/109`.
    let id: String
    var name: String
    var address: ServerAddress
    var trust: ServerTrust
    var token: Token

    struct Token: Hashable, Codable, Sendable {
        /// `root@pam!trame-macbook-pro-7c1e`
        let id: String
        /// Made by the app, which deletes it when the server is forgotten. One that somebody brought may be in use elsewhere.
        let isOwn: Bool

        /// `root@pam`
        var user: Substring { id.prefix { $0 != "!" } }
    }

    init(id: String = UUID().uuidString, name: String, address: ServerAddress, trust: ServerTrust, token: Token) {
        (self.id, self.name, self.address, self.trust, self.token) = (id, name, address, trust, token)
    }
}

nonisolated extension SavedServer: Codable {
    private enum Key: CodingKey { case id, name, address, trust, token }

    /// The address is written the way people type it, and read again with the same care.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        address = try ServerAddress(parsing: values.decode(String.self, forKey: .address))
        trust = try values.decode(ServerTrust.self, forKey: .trust)
        token = try values.decode(Token.self, forKey: .token)
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(address.displayName, forKey: .address)
        try values.encode(trust, forKey: .trust)
        try values.encode(token, forKey: .token)
    }
}

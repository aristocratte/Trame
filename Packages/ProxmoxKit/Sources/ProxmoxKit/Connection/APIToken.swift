import Foundation

public struct UserID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let name: String
    public let realm: String

    public init(name: String, realm: String) {
        self.name = name
        self.realm = realm
    }

    public var description: String { "\(name)@\(realm)" }
}

extension UserID: LooseValue {
    static var expectation: String { "a user such as root@pam" }

    init?(loose value: JSONValue) {
        // The last `@` counts: accounts of a directory often contain one themselves.
        guard case .string(let text) = value, let match = text.wholeMatch(of: /(.+)@([^@]+)/) else { return nil }
        self.init(name: String(match.1), realm: String(match.2))
    }
}

/// A Proxmox API token, the only credential the app ever keeps.
public struct APIToken: Hashable, Sendable {
    /// `root@pam!trame`
    public let id: String
    public let secret: String

    public enum ParsingError: Error, Equatable, Sendable {
        case malformedID
        case malformedSecret
    }

    /// Also accepts a whole `PVEAPIToken=root@pam!trame=…` pasted as the id, with an empty secret.
    public init(id: String, secret: String) throws(ParsingError) {
        var id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        var secret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if id.hasPrefix(Self.scheme) {
            id.removeFirst(Self.scheme.count)
        }
        if secret.isEmpty, let separator = id.lastIndex(of: "=") {
            secret = String(id[id.index(after: separator)...])
            id = String(id[..<separator])
        }
        guard id.wholeMatch(of: /[^\s:\/]+@[A-Za-z][A-Za-z0-9._\-]*![A-Za-z][A-Za-z0-9._\-]*/) != nil else {
            throw .malformedID
        }
        guard UUID(uuidString: secret) != nil else { throw .malformedSecret }

        self.id = id
        self.secret = secret
    }

    private static let scheme = "PVEAPIToken="

    var authorizationHeader: String { "\(Self.scheme)\(id)=\(secret)" }
}

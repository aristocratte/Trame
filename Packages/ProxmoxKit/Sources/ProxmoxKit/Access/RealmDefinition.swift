import Foundation

/// Where accounts are kept, and how Proxmox makes sure of who enters.
public struct RealmDefinition: Hashable, Sendable, Identifiable {
    /// `maison`, in `camille@maison`
    public var id: String
    public let kind: Kind
    public var comment = ""
    /// Offered first when somebody signs in. There is one at most.
    public var isDefault = false

    // Of a directory: LDAP or Active Directory.
    public var server = ""
    public var fallbackServer = ""
    public var port: Int?
    public var encryption = Encryption.none
    /// Whether the certificate of the directory has to be a good one.
    public var checksCertificate = false
    /// Where people are: `ou=people,dc=maison,dc=lan`.
    public var base = ""
    /// What people type as their name: `uid`.
    public var nameAttribute = ""
    /// Of Active Directory: `maison.lan`.
    public var domain = ""
    /// What Proxmox reads the directory with. Empty: as anybody.
    public var reader = ""
    public var sync = RealmSync()

    // Of a sign-in page that speaks OpenID Connect.
    public var issuer = ""
    public var clientID = ""
    /// What makes the name of the account: `username`, `email`. Chosen once and for all.
    public var nameClaim = ""
    /// Whoever comes gets an account, without any right.
    public var createsAccounts = false
    public var scopes = ""

    /// Of all the realms, as they were read: Proxmox refuses a change made over somebody else's.
    var digest: String?

    public enum Kind: String, Hashable, Sendable {
        /// The accounts of the Linux under Proxmox.
        case pam
        /// Those Proxmox keeps itself.
        case pve
        case ldap, ad, openid
        /// Read, and left alone.
        case other

        /// Always there, with nothing to set but their words.
        public var isBuiltIn: Bool { self == .pam || self == .pve }
        public var isDirectory: Bool { self == .ldap || self == .ad }
        /// Whether the password of its accounts can be chosen from here.
        public var keepsPasswords: Bool { isBuiltIn }
    }

    public enum Encryption: String, CaseIterable, Hashable, Sendable {
        case none = "ldap", tls = "ldaps", startTLS = "ldap+starttls"
    }

    public init(_ id: String, _ kind: Kind) { (self.id, self.kind) = (id, kind) }
}

extension ProxmoxClient {
    /// The two that are always there first.
    public func realms() async throws(ProxmoxError) -> [RealmDefinition] {
        var realms: [RealmDefinition] = []
        for entry in try await api.call(.get, ["access", "domains"]).elements() {
            let name: String = try entry["realm"].decode()
            realms.append(try RealmDefinition(name, entry: try await api.call(.get, ["access", "domains", name])))
        }
        return realms.sorted { ($0.kind.isBuiltIn ? 0 : 1, $0.id) < ($1.kind.isBuiltIn ? 0 : 1, $1.id) }
    }

    /// - Parameters:
    ///   - secret: what goes with `reader`, or with `clientID`.
    ///   - isTried: Proxmox enters the directory with it first, and keeps nothing when it cannot.
    public func add(_ realm: RealmDefinition, secret: String, isTried: Bool) async throws(ProxmoxError) {
        var parameters: Parameters = ["realm": realm.id, "type": realm.kind.rawValue]
        parameters.fill(realm, secret: secret, isTried: isTried)
        parameters["username-claim"] = realm.nameClaim.isEmpty ? nil : realm.nameClaim
        try await api.call(.post, ["access", "domains"], parameters)
    }

    /// - Parameter secret: empty to leave the one there is.
    public func change(_ realm: RealmDefinition, to new: RealmDefinition, secret: String, isTried: Bool) async throws(ProxmoxError) {
        var parameters: Parameters = [:]
        parameters.fill(new, secret: secret, isTried: isTried)
        parameters["delete"] = Set(realm.options.keys).subtracting(new.options.keys).listed
        parameters["digest"] = realm.digest
        try await api.call(.put, ["access", "domains", realm.id], parameters)
    }

    /// Its accounts stay written, and nobody enters with them any more.
    public func remove(_ realm: RealmDefinition) async throws(ProxmoxError) {
        try await api.call(.delete, ["access", "domains", realm.id])
    }

    /// Makes accounts and groups of those of the directory.
    ///
    /// - Parameter isTrial: writes nothing. What would be done is in the log of the task, see `RealmSyncReport`.
    public func synchronise(_ realm: RealmDefinition.ID, _ sync: RealmSync, isTrial: Bool) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["access", "domains", realm, "sync"], [
            "scope": sync.scope.rawValue, "enable-new": sync.enablesNew ? "1" : "0", "remove-vanished": sync.removals.text, "dry-run": isTrial ? "1" : "0",
        ]).decode())
    }
}

extension Parameters {
    fileprivate mutating func fill(_ realm: RealmDefinition, secret: String, isTried: Bool) {
        for (name, value) in realm.options.sorted(by: { $0.key < $1.key }) { self[name] = value }
        if !secret.isEmpty { self[realm.kind == .openid ? "client-key" : "password"] = secret }
        if realm.kind.isDirectory, isTried { self["check-connection"] = "1" }
    }
}

extension RealmDefinition {
    init(_ name: String, entry: Payload) throws(ProxmoxError) {
        self.init(name, Kind(rawValue: try entry["type"].decode()) ?? .other)
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        func flag(_ name: String) throws(ProxmoxError) -> Bool { try entry[name].decodeIfPresent() ?? false }
        (comment, isDefault, digest) = (try text("comment"), try flag("default"), try entry["digest"].decodeIfPresent())
        (server, fallbackServer, port) = (try text("server1"), try text("server2"), try entry["port"].decodeIfPresent())
        let isSecure = try flag("secure")
        // The second is the older way to say it.
        encryption = Encryption(rawValue: try text("mode")) ?? (isSecure ? .tls : .none)
        checksCertificate = try flag("verify")
        (base, nameAttribute, domain, reader) = (try text("base_dn"), try text("user_attr"), try text("domain"), try text("bind_dn"))
        sync = try RealmSync(entry: entry)
        (issuer, clientID, nameClaim, scopes) = (try text("issuer-url"), try text("client-id"), try text("username-claim"), try text("scopes"))
        createsAccounts = try flag("autocreate")
    }

    /// Those that say something, by the names of Proxmox. The secret is never among them.
    var options: [String: String] {
        var options = ["comment": comment]
        options["default"] = isDefault ? "1" : nil
        if kind.isDirectory {
            options.merge([
                "server1": server, "server2": fallbackServer, "mode": encryption == .none ? "" : encryption.rawValue, "base_dn": base, "user_attr": nameAttribute, "bind_dn": reader,
            ]) { $1 }
            options["port"] = port.map(String.init)
            options["verify"] = checksCertificate ? "1" : nil
            options["domain"] = kind == .ad ? domain : nil
            options.merge(sync.options) { $1 }
        }
        if kind == .openid {
            options.merge(["issuer-url": issuer, "client-id": clientID, "scopes": scopes]) { $1 }
            options["autocreate"] = createsAccounts ? "1" : nil
        }
        return options.filter { !$0.value.isEmpty }
    }
}

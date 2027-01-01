import Foundation

/// Everybody who can enter a server, and all that has been granted there.
public struct Accounts: Hashable, Sendable {
    public internal(set) var users: [Account]
    public internal(set) var groups: [AccountGroup]
    public internal(set) var roles: [AccessRole]
    /// `root@pam` is never there: he can do everything anyway.
    public internal(set) var grants: [AccessGrant]

    /// In an order of their own, `root@pam` first: Proxmox gives them in another one each time.
    public init(users: [Account], groups: [AccountGroup], roles: [AccessRole], grants: [AccessGrant]) {
        let people = users.sorted(using: KeyPathComparator(\.id.description, comparator: .localizedStandard))
        self.users = people.filter { $0.id == .root } + people.filter { $0.id != .root }
        self.groups = groups.sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard))
        self.roles = roles.sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard))
        self.grants = grants.sorted { ($0.path, $0.holder.name, $0.role) < ($1.path, $1.holder.name, $1.role) }
    }

    public subscript(user: UserID) -> Account? { users.first { $0.id == user } }

    public func members(of group: AccountGroup.ID) -> [Account] { users.filter { $0.groups.contains(group) } }
}

/// Somebody who can enter a server, with the programs that do it in his name.
public struct Account: Hashable, Sendable, Identifiable {
    public var id: UserID
    public var isOn = true
    /// `nil`: it has none.
    public var end: Date?
    public var firstName = ""
    public var lastName = ""
    public var mail = ""
    public var comment = ""
    public var groups: Set<AccountGroup.ID> = []
    public var tokens: [AccountToken] = []

    public init(_ id: UserID) { self.id = id }

    public var holder: AccessHolder { .user(id.description) }
}

/// What a program enters with, in the name of an account. Its secret is only known when it is made.
public struct AccountToken: Hashable, Sendable, Identifiable {
    /// `sauvegarde`, in `root@pam!sauvegarde`
    public var name: String
    /// It can do all that its account can. Otherwise only what it has been granted itself, as long as its account can do it too.
    public var isUnrestricted: Bool
    public var end: Date?
    public var comment = ""

    public init(_ name: String, isUnrestricted: Bool) { (self.name, self.isUnrestricted) = (name, isUnrestricted) }

    public var id: String { name }

    public func holder(of user: UserID) -> AccessHolder { .token("\(user)!\(name)") }
}

/// Who is in it is written on each account.
public struct AccountGroup: Hashable, Sendable, Identifiable {
    public var name: String
    public var comment = ""

    public init(_ name: String, comment: String = "") { (self.name, self.comment) = (name, comment) }

    public var id: String { name }
}

extension ProxmoxClient {
    public func accounts() async throws(ProxmoxError) -> Accounts {
        // First: an account that may not see them would find a server where nobody can do anything.
        let grants = try await grants()
        return Accounts(users: try await users(), groups: try await groups(), roles: try await roles(), grants: grants)
    }

    func users(_ filter: Parameters = [:]) async throws(ProxmoxError) -> [Account] {
        var parameters = filter
        parameters["full"] = "1"
        return try await api.call(.get, ["access", "users"], parameters).elements().map(Account.init(entry:))
    }

    func groups() async throws(ProxmoxError) -> [AccountGroup] {
        try await api.call(.get, ["access", "groups"]).elements().map { group throws(ProxmoxError) in
            AccountGroup(try group["groupid"].decode(), comment: try group["comment"].decodeIfPresent() ?? "")
        }
    }

    func roles() async throws(ProxmoxError) -> [AccessRole] {
        try await api.call(.get, ["access", "roles"]).elements().map { role throws(ProxmoxError) in
            let privileges: String = try role["privs"].decodeIfPresent() ?? ""
            return AccessRole(name: try role["roleid"].decode(), privileges: privileges.split(separator: ",").map(String.init).sorted(), isBuiltIn: try role["special"].decodeIfPresent() ?? false)
        }
    }
}

extension Account {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        self.init(try entry["userid"].decode())
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        isOn = try entry["enable"].decodeIfPresent() ?? true
        end = try entry["expire"].decodeEnd()
        (firstName, lastName) = (try text("firstname"), try text("lastname"))
        (mail, comment) = (try text("email"), try text("comment"))
        groups = Set(try text("groups").split(separator: ",").map(String.init))
        guard !entry["tokens"].isAbsent else { return }
        tokens = try entry["tokens"].elements().map { token throws(ProxmoxError) in
            var found = AccountToken(try token["tokenid"].decode(), isUnrestricted: try token["privsep"].decodeIfPresent() == false)
            found.end = try token["expire"].decodeEnd()
            // A blank stands for none, see `AccountToken.parameters`.
            found.comment = (try token["comment"].decodeIfPresent() ?? "").trimmingCharacters(in: .whitespaces)
            return found
        }
    }
}

extension Payload {
    /// `0` for what never ends.
    fileprivate func decodeEnd() throws(ProxmoxError) -> Date? {
        let seconds: Int64 = try decodeIfPresent() ?? 0
        return seconds == 0 ? nil : Date(timeIntervalSince1970: Double(seconds))
    }
}

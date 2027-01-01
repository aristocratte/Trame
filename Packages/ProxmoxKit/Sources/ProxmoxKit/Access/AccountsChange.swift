import Foundation

/// One thing to change in who can enter a server, or in what they can do there.
public enum AccountsChange: Hashable, Sendable {
    /// With what he will type to enter, when Proxmox is the one that keeps it.
    case add(Account, NewPassword? = nil)
    case update(Account)
    case remove(UserID)
    case updateToken(AccountToken, of: UserID)
    /// Whoever enters with it is out. It is also what a new secret does to those who have the old one.
    case removeToken(AccountToken.ID, of: UserID)
    case addGroup(AccountGroup)
    case updateGroup(AccountGroup)
    case removeGroup(AccountGroup.ID)
    case addRole(AccessRole)
    case updateRole(AccessRole)
    case removeRole(AccessRole.ID)
    case give(AccessGrant)
    case revoke(AccessGrant)
}

extension Accounts {
    /// What a change makes of them, the way Proxmox does it: what is granted goes with whom, or with what, it is about.
    public func applying(_ change: AccountsChange) -> Accounts {
        var new = self
        switch change {
        case .add(let account, _): new.users.append(account)
        case .update(let account): new.users = users.map { $0.id == account.id ? account : $0 }
        case .remove(let user):
            new.users.removeAll { $0.id == user }
            new.grants.removeAll { $0.holder.account == user.description }
        case .updateToken(let token, let user): new.update(user) { account in account.tokens = account.tokens.map { $0.id == token.id ? token : $0 } }
        case .removeToken(let name, let user):
            new.update(user) { $0.tokens.removeAll { $0.id == name } }
            new.grants.removeAll { $0.holder == .token("\(user)!\(name)") }
        case .addGroup(let group): new.groups.append(group)
        case .updateGroup(let group): new.groups = groups.map { $0.id == group.id ? group : $0 }
        case .removeGroup(let name):
            new.groups.removeAll { $0.id == name }
            for index in new.users.indices { new.users[index].groups.remove(name) }
            new.grants.removeAll { $0.holder == .group(name) }
        case .addRole(let role): new.roles.append(role)
        case .updateRole(let role): new.roles = roles.map { $0.id == role.id ? role : $0 }
        case .removeRole(let name):
            new.roles.removeAll { $0.id == name }
            new.grants.removeAll { $0.role == name }
        case .give(let grant):
            new.grants.removeAll { $0.id == grant.id }
            // Proxmox says yes, and writes nothing: he can do everything as it is.
            if grant.holder != .user("\(UserID.root)") { new.grants.append(grant) }
        case .revoke(let grant): new.grants.removeAll { $0.id == grant.id }
        }
        return Accounts(users: new.users, groups: new.groups, roles: new.roles, grants: new.grants)
    }

    private mutating func update(_ user: UserID, _ change: (inout Account) -> Void) {
        guard let index = users.firstIndex(where: { $0.id == user }) else { return }
        change(&users[index])
    }
}

extension ProxmoxClient {
    public func change(_ change: AccountsChange) async throws(ProxmoxError) {
        let access = ["access"]
        switch change {
        case .add(let account, let password):
            var parameters = account.parameters
            parameters["userid"] = "\(account.id)"
            parameters["password"] = password?.text
            try await api.call(.post, access + ["users"], parameters)
        case .update(let account): try await api.call(.put, access + ["users", "\(account.id)"], account.parameters)
        case .remove(let user): try await api.call(.delete, access + ["users", "\(user)"])
        case .updateToken(let token, let user): try await api.call(.put, access + ["users", "\(user)", "token", token.name], token.parameters)
        case .removeToken(let name, let user): try await delete(token: "\(user)!\(name)")
        case .addGroup(let group): try await api.call(.post, access + ["groups"], ["groupid": group.name, "comment": group.comment])
        case .updateGroup(let group): try await api.call(.put, access + ["groups", group.name], ["comment": group.comment])
        case .removeGroup(let name): try await api.call(.delete, access + ["groups", name])
        case .addRole(let role): try await api.call(.post, access + ["roles"], ["roleid": role.name, "privs": role.privileges.joined(separator: ",")])
        case .updateRole(let role): try await api.call(.put, access + ["roles", role.name], ["privs": role.privileges.joined(separator: ",")])
        case .removeRole(let name): try await api.call(.delete, access + ["roles", name])
        case .give(let grant): try await give(grant)
        case .revoke(let grant): try await revoke(grant)
        }
    }
}

extension Account {
    /// All of them: one that is left out would stay as it was.
    fileprivate var parameters: Parameters {
        [
            "enable": isOn ? "1" : "0", "expire": end.parameter, "firstname": firstName, "lastname": lastName, "email": mail, "comment": comment,
            "groups": groups.sorted().joined(separator: ","),
        ]
    }
}

extension AccountToken {
    /// Proxmox takes an empty comment for nothing to change. A blank does take the place of the old one.
    var parameters: Parameters { ["privsep": isUnrestricted ? "0" : "1", "expire": end.parameter, "comment": comment.isEmpty ? " " : comment] }
}

extension Date? {
    fileprivate var parameter: String { map { String(Int64($0.timeIntervalSince1970)) } ?? "0" }
}

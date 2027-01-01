import Foundation
import ProxmoxKit

/// Who may enter the copy. The accounts are the kind the server has, and none of them is real.
actor AccountsCopy: AccountsLink {
    private unowned let link: RecordedLink
    private var state: Accounts
    private var pools: [ResourcePool] = []
    private var domains: [RealmDefinition]
    private var guarded: [GuardedAccount]

    init(beside link: RecordedLink) {
        self.link = link
        func token(_ name: String, _ comment: String = "", isUnrestricted: Bool = false) -> AccountToken {
            var token = AccountToken(name, isUnrestricted: isUnrestricted)
            token.comment = comment
            return token
        }
        var (root, assistant, trial) = (Account(.root), Account(UserID(name: "assistant", realm: "pve")), Account(UserID(name: "essai", realm: "pve")))
        root.mail = "admin@example.com"
        root.tokens = [token("domotique", isUnrestricted: true), token(ThisMac.current.tokenName(for: .root), ThisMac.current.comment, isUnrestricted: true)]
        (assistant.comment, assistant.tokens) = ("Compte réservé à l’assistant", [token("principal")])
        (trial.groups, trial.tokens) = (["essais"], [token("application")])
        let grants = [assistant.holder, assistant.tokens[0].holder(of: assistant.id)].map { AccessGrant(path: "/", holder: $0, role: "Administrator", reachesBelow: true) }
        state = Accounts(users: [root, assistant, trial], groups: [AccountGroup("essais")], roles: ProxmoxCatalog.roles.map { AccessRole(name: $0.name, privileges: $0.privileges, isBuiltIn: true) }, grants: grants)
        var (pam, pve) = (RealmDefinition("pam", .pam), RealmDefinition("pve", .pve))
        (pam.comment, pve.comment) = ("Linux PAM standard authentication", "Proxmox VE authentication server")
        domains = [pam, pve]
        // Too many wrong codes, to try what lets somebody in again.
        guarded = [GuardedAccount(trial.id, factors: [SecondFactor(id: "totp:0b0b1c5e", kind: .codes, comment: "Téléphone", createdAt: RecordedServer.date)], areCodesLocked: true)]
    }

    // Accounts

    func accounts() -> Accounts { state }

    func change(_ change: AccountsChange) throws(ProxmoxError) {
        try state.check(change)
        if case .remove(let user) = change { guarded.removeAll { $0.id == user } }
        state = state.applying(change)
    }

    func set(_ password: NewPassword, of user: UserID) throws(ProxmoxError) { if state[user] == nil { throw .rejected("no such user ('\(user)')") } }

    func create(_ token: AccountToken, for user: UserID) throws(ProxmoxError) -> APIToken {
        guard var account = state[user] else { throw .rejected("no such user ('\(user)')") }
        if account.tokens.contains(where: { $0.id == token.id }) { throw .invalid("tokenid", "Token already exists.") }
        account.tokens.append(token)
        state = state.applying(.update(account))
        return try secret(of: token, user)
    }

    func renew(_ token: AccountToken, of user: UserID, holding grants: [AccessGrant]) throws(ProxmoxError) -> (token: APIToken, lost: [AccessGrant]) { (try secret(of: token, user), []) }

    private func secret(of token: AccountToken, _ user: UserID) throws(ProxmoxError) -> APIToken {
        do { return try APIToken(id: "\(user)!\(token.name)", secret: UUID().uuidString.lowercased()) } catch { throw .invalid("tokenid", "invalid format") }
    }

    // Pools

    func resourcePools() -> [ResourcePool] { pools }

    func add(_ pool: ResourcePool) throws(ProxmoxError) {
        if pools.contains(where: { $0.id == pool.id }) { throw .rejected("create pool failed: pool '\(pool.id)' already exists") }
        leave(pool.machines)
        pools.append(pool)
    }

    func change(_ pool: ResourcePool, to new: ResourcePool) throws(ProxmoxError) {
        guard let index = pools.firstIndex(where: { $0.id == pool.id }) else { throw .rejected("update pools failed: pool '\(pool.id)' does not exist") }
        leave(new.machines)
        pools[index] = new
    }

    func remove(_ pool: ResourcePool) throws(ProxmoxError) {
        if let inner = pools.first(where: { $0.id.hasPrefix("\(pool.id)/") }) { throw .rejected("delete pool failed: pool '\(pool.id)' is not empty (contains pool '\(inner.id)')") }
        pools.removeAll { $0.id == pool.id }
        for grant in state.grants where grant.path == "/pool/\(pool.id)" { state = state.applying(.revoke(grant)) }
    }

    private func leave(_ machines: Set<Machine.ID>) { for index in pools.indices { pools[index].machines.subtract(machines) } }

    // Realms

    func realms() -> [RealmDefinition] { domains }

    func add(_ realm: RealmDefinition, secret: String, isTried: Bool) throws(ProxmoxError) {
        if domains.contains(where: { $0.id == realm.id }) { throw .rejected("add auth server failed: domain '\(realm.id)' already exists") }
        try enter(realm, isTried: isTried, to: "add")
        write(realm)
    }

    func change(_ realm: RealmDefinition, to new: RealmDefinition, secret: String, isTried: Bool) throws(ProxmoxError) {
        try enter(new, isTried: isTried, to: "update")
        write(new)
    }

    func remove(_ realm: RealmDefinition) { domains.removeAll { $0.id == realm.id } }

    private func write(_ realm: RealmDefinition) {
        if realm.isDefault { for index in domains.indices { domains[index].isDefault = false } }
        if let index = domains.firstIndex(where: { $0.id == realm.id }) { domains[index] = realm } else { domains.append(realm) }
    }

    /// Nobody answers behind a name without a dot.
    private func enter(_ realm: RealmDefinition, isTried: Bool, to verb: String) throws(ProxmoxError) {
        if isTried, realm.kind.isDirectory, !realm.server.contains(".") { throw .rejected("\(verb) auth server failed: \(realm.server): Name or service not known") }
    }

    /// Its directory holds two people and a group.
    func synchronise(_ realm: RealmDefinition.ID, _ sync: RealmSync, isTrial: Bool) async throws(ProxmoxError) -> TaskID {
        let known = Set(state.users.map(\.id.description) + state.groups.map(\.name))
        let people = sync.scope == .groups ? [] : ["camille", "zoe"].map { UserID(name: $0, realm: realm) }
        let groups = sync.scope == .users ? [] : ["famille-\(realm)"]
        let gone = sync.removals.contains(.entry) && sync.scope != .groups ? state.users.map(\.id).filter { $0.realm == realm && !people.contains($0) } : []
        let log = gone.map { "remove user '\($0)'" } + people.map { "\(known.contains("\($0)") ? "updating" : "adding") user '\($0)'" } + groups.map { "\(known.contains($0) ? "updating" : "adding") group '\($0)'" }
        return try await link.book.start(isTrial ? "auth-realm-sync-test" : "auth-realm-sync", about: realm, lasting: 1.5, writing: ["starting sync for realm \(realm)", "got data from server"] + log) { [weak self] () async throws(ProxmoxError) in
            if !isTrial { await self?.take(people.filter { !known.contains("\($0)") }, groups.filter { !known.contains($0) }, isOn: sync.enablesNew, without: gone) }
        }
    }

    private func take(_ people: [UserID], _ groups: [String], isOn: Bool, without gone: [UserID]) {
        let arrivals = people.map { id in
            var account = Account(id)
            account.isOn = isOn
            return AccountsChange.add(account)
        }
        state = (gone.map(AccountsChange.remove) + arrivals + groups.map { .addGroup(AccountGroup($0)) }).reduce(state) { $0.applying($1) }
    }

    // Second factors

    func guardedAccounts() -> [GuardedAccount] { guarded }

    func unlockFactors(of user: UserID) { update(user) { ($0.areCodesLocked, $0.lockedUntil) = (false, nil) } }

    func remove(_ factor: SecondFactor, of user: UserID) {
        update(user) { $0.factors.removeAll { $0.id == factor.id } }
        guarded.removeAll { $0.factors.isEmpty }
    }

    func turn(_ factor: SecondFactor, on isOn: Bool, of user: UserID) {
        update(user) { account in account.factors = account.factors.map { $0.id == factor.id ? SecondFactor(id: $0.id, kind: $0.kind, comment: $0.comment, createdAt: $0.createdAt, isOn: isOn) : $0 } }
    }

    /// Every code is good but this one.
    func add(_ seed: CodeSeed, to user: UserID, on server: String, named name: String, code: String) throws(ProxmoxError) {
        if code.filter({ !$0.isWhitespace }) == "000000" { throw .rejected("failed to verify TOTP challenge") }
        append(SecondFactor(id: "totp:\(UUID().uuidString.lowercased())", kind: .codes, comment: name, createdAt: .now), to: user)
    }

    func makeRecoveryCodes(for user: UserID) throws(ProxmoxError) -> [String] {
        if guarded.first(where: { $0.id == user })?.factors.contains(where: { $0.kind == .recovery }) == true { throw .rejected("user already has recovery keys") }
        append(SecondFactor(id: "recovery", kind: .recovery, createdAt: .now), to: user)
        return (0..<10).map { _ in (0..<4).map { _ in String(format: "%04x", UInt16.random(in: .min ... .max)) }.joined(separator: "-") }
    }

    private func append(_ factor: SecondFactor, to user: UserID) {
        if !guarded.contains(where: { $0.id == user }) { guarded.append(GuardedAccount(user, factors: [])) }
        update(user) { $0.factors.append(factor) }
    }

    private func update(_ user: UserID, _ change: (inout GuardedAccount) -> Void) { if let index = guarded.firstIndex(where: { $0.id == user }) { change(&guarded[index]) } }
}

nonisolated extension Accounts {
    /// Turns down what Proxmox turns down, in its words.
    fileprivate func check(_ change: AccountsChange) throws(ProxmoxError) {
        switch change {
        case .add(let account, _): if self[account.id] != nil { throw .rejected("create user failed: user '\(account.id)' already exists") }
        case .addGroup(let group): if groups.contains(where: { $0.id == group.id }) { throw .rejected("create group failed: group '\(group.id)' already exists") }
        case .addRole(let role):
            if role.name.uppercased().hasPrefix("PVE") { throw .invalid("roleid", "cannot use role ID starting with the (case-insensitive) 'PVE' namespace") }
            if roles.contains(where: { $0.id == role.id }) { throw .rejected("create role failed: role '\(role.id)' already exists") }
        case .updateRole(let role): if roles.first(where: { $0.id == role.id })?.isBuiltIn != false { throw .rejected("auto-generated role '\(role.id)' cannot be modified") }
        case .removeRole(let name): if roles.first(where: { $0.id == name })?.isBuiltIn != false { throw .rejected("auto-generated role '\(name)' cannot be deleted") }
        case .give(let grant):
            if !roles.contains(where: { $0.id == grant.role }) { throw .rejected("role '\(grant.role)' does not exist") }
            if !AccessDirectory(self).holders.contains(grant.holder) { throw .rejected("'\(grant.holder.name)' does not exist") }
        case .update, .remove, .updateToken, .removeToken, .updateGroup, .removeGroup, .revoke: break
        }
    }
}

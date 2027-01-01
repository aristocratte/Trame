extension Accounts {
    /// What is written that counts for somebody: on one path, what is given to him replaces what his groups give.
    ///
    /// A token without restrictions has what its account has.
    public func grants(for holder: AccessHolder) -> [AccessGrant] {
        if let (account, token) = token(holder), token.isUnrestricted { return grants(for: account.holder) }
        let groups = groups(of: holder)
        let own = Set(grants.filter { $0.holder == holder }.map(\.path))
        return grants.filter { $0.holder == holder || groups.contains($0.holder) && !own.contains($0.path) }
    }

    /// All that somebody can do somewhere, worked out the way Proxmox does.
    ///
    /// - Parameter pools: what is granted on one holds for the machines and the storages in it.
    public func privileges(of holder: AccessHolder, at path: String, in pools: [ResourcePool] = []) -> Set<String> {
        if holder == .user("\(UserID.root)") { return Set(roles.flatMap(\.privileges)) }
        guard case .token = holder else { return granted(to: holder, at: path, in: pools) }
        guard let (account, token) = token(holder) else { return [] }
        // Never more than its account.
        let most = privileges(of: account.holder, at: path, in: pools)
        return token.isUnrestricted ? most : most.intersection(granted(to: holder, at: path, in: pools))
    }

    /// Whether he can change what anybody may do, himself included: nothing is out of his reach.
    public func isAdministrator(_ holder: AccessHolder) -> Bool { privileges(of: holder, at: "/").contains("Permissions.Modify") }

    func token(_ holder: AccessHolder) -> (account: Account, token: AccountToken)? {
        for account in users { if let token = account.tokens.first(where: { $0.holder(of: account.id) == holder }) { return (account, token) } }
        return nil
    }

    private func granted(to holder: AccessHolder, at path: String, in pools: [ResourcePool]) -> Set<String> {
        let homes = pools.filter { pool in pool.machines.contains { path == "/vms/\($0)" } || pool.storages.contains { path == "/storage/\($0)" } }
        let given = ([path] + homes.map { "/pool/\($0.id)" }).reduce(into: Set<String>()) { $0.formUnion(nearestRoles(of: holder, at: $1)) }
        // This one takes away what the others give, wherever it comes from.
        if given.contains("NoAccess") { return [] }
        return Set(roles.filter { given.contains($0.name) }.flatMap(\.privileges))
    }

    /// Of all that is written on the way to a path, what is nearest to it. A role that is not there any more counts for nothing.
    private func nearestRoles(of holder: AccessHolder, at path: String) -> Set<String> {
        let groups = groups(of: holder)
        for step in AccessGrant.wayUp(from: path) {
            let here = grants.filter { $0.path == step && ($0.reachesBelow || step == path) && ($0.holder == holder || groups.contains($0.holder)) }
            let own = here.filter { $0.holder == holder }
            if !here.isEmpty { return Set((own.isEmpty ? here : own).map(\.role)) }
        }
        return []
    }

    private func groups(of holder: AccessHolder) -> Set<AccessHolder> {
        guard case .user(let name) = holder else { return [] }
        return Set(users.first { $0.id.description == name }?.groups.map(AccessHolder.group) ?? [])
    }
}

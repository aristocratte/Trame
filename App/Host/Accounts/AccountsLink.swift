import ProxmoxKit

/// Who may enter the server, and do what.
nonisolated protocol AccountsLink: Sendable {
    func accounts() async throws(ProxmoxError) -> Accounts
    func change(_ change: AccountsChange) async throws(ProxmoxError)
    /// Of an account that Proxmox, or the Linux under it, keeps itself.
    func set(_ password: NewPassword, of user: UserID) async throws(ProxmoxError)
    // The only two that tell a secret, and they tell it once.
    func create(_ token: AccountToken, for user: UserID) async throws(ProxmoxError) -> APIToken
    func renew(_ token: AccountToken, of user: UserID, holding grants: [AccessGrant]) async throws(ProxmoxError) -> (token: APIToken, lost: [AccessGrant])

    func resourcePools() async throws(ProxmoxError) -> [ResourcePool]
    func add(_ pool: ResourcePool) async throws(ProxmoxError)
    func change(_ pool: ResourcePool, to new: ResourcePool) async throws(ProxmoxError)
    func remove(_ pool: ResourcePool) async throws(ProxmoxError)

    func realms() async throws(ProxmoxError) -> [RealmDefinition]
    func add(_ realm: RealmDefinition, secret: String, isTried: Bool) async throws(ProxmoxError)
    func change(_ realm: RealmDefinition, to new: RealmDefinition, secret: String, isTried: Bool) async throws(ProxmoxError)
    func remove(_ realm: RealmDefinition) async throws(ProxmoxError)
    func synchronise(_ realm: RealmDefinition.ID, _ sync: RealmSync, isTrial: Bool) async throws(ProxmoxError) -> TaskID

    func guardedAccounts() async throws(ProxmoxError) -> [GuardedAccount]
    func unlockFactors(of user: UserID) async throws(ProxmoxError)
    func remove(_ factor: SecondFactor, of user: UserID) async throws(ProxmoxError)
    func turn(_ factor: SecondFactor, on isOn: Bool, of user: UserID) async throws(ProxmoxError)
    func add(_ seed: CodeSeed, to user: UserID, on server: String, named name: String, code: String) async throws(ProxmoxError)
    func makeRecoveryCodes(for user: UserID) async throws(ProxmoxError) -> [String]
}

nonisolated extension ProxmoxClient: AccountsLink {}

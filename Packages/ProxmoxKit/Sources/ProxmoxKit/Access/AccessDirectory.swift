import Foundation

/// Everybody a role can be given to, and the roles there are.
public struct AccessDirectory: Hashable, Sendable {
    public let holders: [AccessHolder]
    public let roles: [AccessRole]
    /// The tokens that can do all that their user can: a role given to one of them changes nothing.
    public let unrestrictedTokens: Set<AccessHolder>

    public init(holders: [AccessHolder], roles: [AccessRole], unrestrictedTokens: Set<AccessHolder> = []) {
        self.holders = holders
        self.roles = roles
        self.unrestrictedTokens = unrestrictedTokens
    }

    /// Users, each followed by its tokens, then groups.
    public init(_ accounts: Accounts) {
        var (people, unrestricted): ([AccessHolder], Set<AccessHolder>) = ([], [])
        for user in accounts.users {
            people.append(user.holder)
            for token in user.tokens.sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard)) {
                people.append(token.holder(of: user.id))
                if token.isUnrestricted { unrestricted.insert(token.holder(of: user.id)) }
            }
        }
        self.init(holders: people + accounts.groups.map { .group($0.name) }, roles: accounts.roles, unrestrictedTokens: unrestricted)
    }
}

public struct AccessRole: Hashable, Sendable, Identifiable {
    /// `PVEVMUser`
    public let name: String
    /// `VM.Audit`, `VM.Console`…
    public let privileges: [String]
    /// Comes with Proxmox, which lets nobody change it.
    public let isBuiltIn: Bool

    public var id: String { name }

    public init(name: String, privileges: [String], isBuiltIn: Bool = false) { (self.name, self.privileges, self.isBuiltIn) = (name, privileges, isBuiltIn) }
}

extension ProxmoxClient {
    /// Only those who can sign in. An account that manages nobody only finds itself there.
    public func accessDirectory() async throws(ProxmoxError) -> AccessDirectory {
        AccessDirectory(Accounts(users: try await users(["enabled": "1"]), groups: try await groups(), roles: try await roles(), grants: []))
    }
}

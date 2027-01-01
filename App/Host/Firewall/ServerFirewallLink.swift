import ProxmoxKit

/// The firewall of the whole server, those of its hosts and machines, and what their rules share.
nonisolated protocol ServerFirewallLink: Sendable {
    func firewall(of place: FirewallPlace) async throws(ProxmoxError) -> Firewall
    /// With the digests of the firewall on screen: Proxmox refuses the change if somebody else has made one since.
    func change(_ change: FirewallChange, of place: FirewallPlace, digests: Firewall.Digests) async throws(ProxmoxError)
    func firewallLog(of place: FirewallPlace, after line: Int?) async throws(ProxmoxError) -> FirewallLog

    func firewallMacros() async throws(ProxmoxError) -> [FirewallMacro]
    func securityGroups() async throws(ProxmoxError) -> [SecurityGroup]
    func addSecurityGroup(_ name: String, comment: String) async throws(ProxmoxError)
    /// The rules that use it follow its new name.
    func renameSecurityGroup(_ old: String, to name: String, comment: String) async throws(ProxmoxError)
    func removeSecurityGroup(_ name: String) async throws(ProxmoxError)

    /// How this Mac comes in.
    func wayIn() async -> WayIn?
    func hostAddresses() async throws(ProxmoxError) -> [Node.ID: String]
    /// Puts the firewall of the whole server up without a chance of being shut out by it.
    func raiseFirewall(watchedBy nodes: [Node.ID], isRehearsed: Bool) async throws(ProxmoxError) -> FirewallRaising
}

nonisolated extension ProxmoxClient: ServerFirewallLink {}

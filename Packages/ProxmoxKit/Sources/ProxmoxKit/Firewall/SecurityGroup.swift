/// Rules that are written once for the whole server, and used by name in the firewalls of its hosts and machines.
public struct SecurityGroup: Hashable, Sendable, Identifiable {
    public let name: String
    public let comment: String?
    public let rules: [FirewallRule]

    public var id: String { name }

    public init(name: String, comment: String? = nil, rules: [FirewallRule] = []) {
        self.name = name
        self.comment = comment
        self.rules = rules
    }
}

extension ProxmoxClient {
    private static let groups = ["cluster", "firewall", "groups"]

    public func securityGroups() async throws(ProxmoxError) -> [SecurityGroup] {
        var groups: [SecurityGroup] = []
        for entry in try await api.call(.get, Self.groups).elements() {
            let name: String = try entry["group"].decode()
            let rules = try await firewall(of: .group(name)).rules
            groups.append(SecurityGroup(name: name, comment: try entry["comment"].decodeIfPresent(), rules: rules))
        }
        return groups
    }

    public func addSecurityGroup(_ name: String, comment: String) async throws(ProxmoxError) {
        var parameters: Parameters = ["group": name]
        parameters["comment"] = comment.isEmpty ? nil : comment
        try await api.call(.post, Self.groups, parameters)
    }

    /// The rules that use it follow its new name. Under the same one, only the comment changes.
    public func renameSecurityGroup(_ old: String, to name: String, comment: String) async throws(ProxmoxError) {
        try await api.call(.post, Self.groups, ["group": name, "rename": old, "comment": comment])
    }

    /// With its rules: Proxmox wants them out first. Those that use it stay, and do nothing any more.
    public func removeSecurityGroup(_ name: String) async throws(ProxmoxError) {
        let content = try await firewall(of: .group(name))
        // From the last one, so that the places of the others do not change.
        for rule in content.rules.reversed() { try await change(.removeRule(rule.id), of: .group(name), digests: .init()) }
        try await api.call(.delete, Self.groups + [name])
    }
}

/// One change to a firewall, applied at once.
public enum FirewallChange: Hashable, Sendable {
    case options(ConfigurationChange)
    /// Proxmox puts a new rule first.
    case addRule(FirewallRule)
    /// The rule with the same id.
    case replaceRule(FirewallRule)
    /// To the place it has once it has moved.
    case moveRule(FirewallRule.ID, to: Int)
    case removeRule(FirewallRule.ID)
    case addAlias(FirewallAlias)
    /// Proxmox does not follow a new name into the rules that use the old one.
    case replaceAlias(String, by: FirewallAlias)
    case removeAlias(String)
    case addSet(name: String, comment: String)
    /// Here too, the rules keep the old name.
    case renameSet(String, to: String, comment: String)
    /// With the addresses in it.
    case removeSet(String)
    case addAddress(AddressSet.Entry, to: String)
    case removeAddress(String, from: String)
}

extension ProxmoxClient {
    /// - Parameter digests: those of the firewall on screen. A rule is only known by its place, so without them a rule that somebody
    ///   else has just added would have its neighbour changed or removed.
    public func change(_ change: FirewallChange, of place: FirewallPlace, digests: Firewall.Digests) async throws(ProxmoxError) {
        var request = change.request
        guard let path = place.path(of: request.part) else { preconditionFailure("\(place) has no \(request.part)") }
        request.parameters["digest"] = change.guardedPart.flatMap { digests[$0] }
        try await api.call(request.method, path + [request.item].compactMap(\.self), request.parameters)
    }
}

extension FirewallChange {
    /// The part Proxmox compares with its digest. It compares nothing when something is added, or when a whole set goes.
    fileprivate var guardedPart: Firewall.Part? {
        switch self {
        case .options: .options
        case .replaceRule, .moveRule, .removeRule: .rules
        case .replaceAlias, .removeAlias: .aliases
        case .renameSet: .addressSets
        case .removeAddress(_, let set): .addresses(of: set)
        case .addRule, .addAlias, .addSet, .removeSet, .addAddress: nil
        }
    }

    /// The item is what it is about in its part: a name, or the place of a rule.
    fileprivate var request: (method: ProxmoxAPI.Method, part: Firewall.Part, item: String?, parameters: Parameters) {
        switch self {
        case .options(let change):
            return (.put, .options, nil, change.parameters)

        case .addRule(let rule):
            return (.post, .rules, nil, rule.parameters(replacing: false))
        case .replaceRule(let rule):
            return (.put, .rules, String(rule.id), rule.parameters(replacing: true))
        case .moveRule(let id, let place):
            // Proxmox puts it before the rule that is there now, and counts the one that leaves.
            return (.put, .rules, String(id), ["moveto": String(place > id ? place + 1 : place)])
        case .removeRule(let id):
            return (.delete, .rules, String(id), [:])

        case .addAlias(let alias):
            return (.post, .aliases, nil, alias.parameters(naming: "name"))
        case .replaceAlias(let name, let alias):
            return (.put, .aliases, name, alias.parameters(naming: alias.name == name ? nil : "rename"))
        case .removeAlias(let name):
            return (.delete, .aliases, name, [:])

        case .addSet(let name, let comment):
            var parameters: Parameters = ["name": name]
            parameters["comment"] = comment.isEmpty ? nil : comment
            return (.post, .addressSets, nil, parameters)
        case .renameSet(let old, let name, let comment):
            // Under the same name, only the comment changes. Left out, it would stay as it was.
            return (.post, .addressSets, nil, ["name": name, "rename": old, "comment": comment])
        case .removeSet(let name):
            return (.delete, .addresses(of: name), nil, ["force": "1"])
        case .addAddress(let entry, let set):
            var parameters: Parameters = ["cidr": entry.address]
            parameters["nomatch"] = entry.isExcluded ? "1" : nil
            parameters["comment"] = entry.comment
            return (.post, .addresses(of: set), nil, parameters)
        case .removeAddress(let address, let set):
            return (.delete, .addresses(of: set), address, [:])
        }
    }
}

extension FirewallAlias {
    /// - Parameter field: where its name goes, `nil` when it already has it.
    fileprivate func parameters(naming field: String?) -> Parameters {
        var parameters: Parameters = [:]
        if let field { parameters[field] = name }
        parameters["cidr"] = address
        parameters["comment"] = comment
        return parameters
    }
}

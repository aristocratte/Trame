import ProxmoxKit

nonisolated extension Firewall {
    func applying(_ changes: [FirewallChange]) -> Firewall { changes.reduce(self) { $0.applying($1) } }

    /// Whether nothing would be filtered otherwise: rules that are off, and the places of the others, count for nothing.
    func saysTheSame(as other: Firewall) -> Bool {
        func saying(_ firewall: Firewall) -> [FirewallRule] {
            firewall.rules.filter(\.isOn).map { rule in
                var rule = rule
                rule.id = 0
                return rule
            }
        }
        return options == other.options && saying(self) == saying(other)
    }

    /// What a change makes of it, the way Proxmox does it.
    func applying(_ change: FirewallChange) -> Firewall {
        var result = self
        switch change {
        case .options(let change):
            for (option, value) in change.values { result.options[option] = value }
            for option in change.removals { result.options[option] = nil }

        case .addRule(let rule):
            result.rules.insert(rule, at: 0)
        case .replaceRule(let rule):
            if rules.indices.contains(rule.id) { result.rules[rule.id] = rule }
        case .moveRule(let id, let place):
            guard rules.indices.contains(id) else { break }
            let rule = result.rules.remove(at: id)
            result.rules.insert(rule, at: min(max(0, place), result.rules.count))
        case .removeRule(let id):
            if rules.indices.contains(id) { result.rules.remove(at: id) }

        case .addAlias(let alias):
            result.aliases.append(alias)
        case .replaceAlias(let name, let alias):
            result.aliases = aliases.map { $0.name == name ? alias : $0 }
        case .removeAlias(let name):
            result.aliases.removeAll { $0.name == name }

        case .addSet(let name, let comment):
            result.addressSets.append(AddressSet(name: name, comment: comment.isEmpty ? nil : comment, entries: []))
        case .renameSet(let old, let name, let comment):
            result.addressSets = addressSets.map { $0.name == old ? AddressSet(name: name, comment: comment.isEmpty ? nil : comment, entries: $0.entries) : $0 }
        case .removeSet(let name):
            result.addressSets.removeAll { $0.name == name }
        case .addAddress(let entry, let name):
            result.changeSet(name) { $0.append(entry) }
        case .removeAddress(let address, let name):
            result.changeSet(name) { entries in entries.removeAll { $0.address == address } }
        }
        // A rule is known by its place.
        for place in result.rules.indices { result.rules[place].id = place }
        return result
    }

    private mutating func changeSet(_ name: String, _ change: (inout [AddressSet.Entry]) -> Void) {
        guard let index = addressSets.firstIndex(where: { $0.name == name }) else { return }
        var entries = addressSets[index].entries
        change(&entries)
        addressSets[index] = AddressSet(name: name, comment: addressSets[index].comment, entries: entries)
    }
}

nonisolated extension FirewallChange {
    /// Whether it is about a rule that is there: Proxmox knows it by its place alone.
    var countsOnPlaces: Bool {
        switch self {
        case .replaceRule, .moveRule, .removeRule: true
        default: false
        }
    }

    /// The same, once a rule has been put above all the others.
    var underOneMore: FirewallChange {
        switch self {
        case .replaceRule(var rule):
            rule.id += 1
            return .replaceRule(rule)
        case .moveRule(let id, let place): return .moveRule(id + 1, to: place + 1)
        case .removeRule(let id): return .removeRule(id + 1)
        default: return self
        }
    }
}

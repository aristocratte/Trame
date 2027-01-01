import ProxmoxKit

nonisolated extension Firewall {
    /// Says why Proxmox would turn a change down. What a change makes of a firewall is in `applying`.
    ///
    /// - Parameters:
    ///   - shared: the names of the whole server, which its machines can use too.
    ///   - isOfMachine: a machine names its cards `net0`, a host as it likes.
    func check(_ change: FirewallChange, beside shared: Firewall = Firewall(), isOfMachine: Bool = true) throws(ProxmoxError) {
        let book = AddressBook(own: self, shared: shared)
        switch change {
        case .addRule(let rule):
            try Self.check(rule, knowing: book, isOfMachine: isOfMachine)
        case .replaceRule(let rule):
            try checkRule(at: rule.id)
            try Self.check(rule, knowing: book, isOfMachine: isOfMachine)
        case .moveRule(let id, _), .removeRule(let id):
            try checkRule(at: id)
        case .addAlias(let alias):
            if hasAlias(alias.name) { throw .invalid("name", "alias '\(alias.name)' already exists") }
        case .replaceAlias(let name, let alias):
            if !hasAlias(name) { throw .invalid("name", "no such alias") }
            if alias.name.lowercased() != name.lowercased(), hasAlias(alias.name) { throw .invalid("name", "alias '\(alias.name)' already exists") }
        case .addSet(let name, _):
            if hasSet(name) { throw .invalid("name", "IPSet '\(name)' already exists") }
        case .renameSet(let old, let name, _):
            if !hasSet(old) { throw .invalid("name", "IPSet '\(old)' does not exist") }
            if old != name, hasSet(name) { throw .invalid("name", "IPSet '\(name)' does already exist") }
        case .addAddress(let entry, let name):
            guard let set = addressSets.first(where: { $0.name == name }) else { throw .rejected("no such IPSet '\(name)'") }
            if set.entries.contains(where: { $0.address == entry.address }) { throw .invalid("cidr", "address '\(entry.address)' already exists") }
        case .removeAddress(_, let name):
            if !hasSet(name) { throw .rejected("no such IPSet '\(name)'") }
        // Taking away what is not there is no fault.
        case .options, .removeAlias, .removeSet: break
        }
    }

    private func checkRule(at position: Int) throws(ProxmoxError) {
        if !rules.indices.contains(position) { throw .rejected("no rule at position \(position)") }
    }

    private static func check(_ rule: FirewallRule, knowing book: AddressBook, isOfMachine: Bool) throws(ProxmoxError) {
        if let macro = rule.macro, !ProxmoxCatalog.macros.contains(where: { $0.name == macro }) { throw .invalid("macro", "unknown macro '\(macro)'") }
        if isOfMachine, let card = rule.card, card.wholeMatch(of: /net[0-9]+/) == nil { throw .invalid("iface", "value does not match the regex pattern 'net\\d+'") }
        for (field, port) in [("dport", rule.destinationPort), ("sport", rule.sourcePort)] where port != nil {
            guard let transport = rule.transport else { throw .invalid("proto", "missing property - '\(field)' requires this property") }
            if !["dccp", "sctp", "tcp", "udp", "udplite"].contains(transport) { throw .invalid(field, "protocol '\(transport)' does not support ports") }
        }
        for (field, address) in [("source", rule.source), ("dest", rule.destination)] {
            guard let address, AddressText.isNamed(address) else { continue }
            if address.hasPrefix("+") {
                if book.set(named: String(address.dropFirst())) == nil { throw .invalid(field, "no such ipset '\(address.split(separator: "/").last.map { $0.trimmingPrefix("+") } ?? "")'") }
            } else if book.alias(named: address) == nil {
                throw .invalid(field, "no such alias '\(address)'")
            }
        }
    }

    /// Whatever the capitals.
    private func hasAlias(_ name: String) -> Bool { aliases.contains { $0.name.lowercased() == name.lowercased() } }
    private func hasSet(_ name: String) -> Bool { addressSets.contains { $0.name == name } }

    /// As Proxmox lists it: by name, but for the rules, whose order means something.
    var listed: Firewall {
        var listed = self
        listed.aliases.sort { $0.name.lowercased() < $1.name.lowercased() }
        listed.addressSets = addressSets.sorted { $0.name < $1.name }.map { set in
            AddressSet(name: set.name, comment: set.comment, entries: set.entries.sorted { $0.address < $1.address })
        }
        return listed
    }
}

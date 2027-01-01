import ProxmoxKit

/// Whether something is so, as far as anybody can tell from here.
nonisolated enum Guess: Comparable {
    // In this order: the least of several says whether they are all so, the greatest whether one of them is.
    case no, unsure, yes

    init(_ isSo: Bool) { self = isSo ? .yes : .no }
}

/// A new connection from somewhere, that rules are tried on.
nonisolated struct Arrival: Equatable {
    /// `nil` when nobody can tell.
    var source: AddressRange?
    var destination: AddressRange?
    /// `tcp`, as in a rule.
    var transport = "tcp"
    /// `nil` for what has none, like a ping.
    var port: Int?
    /// What it comes in by, `net0` or `tailscale0`, when that is known.
    var card: String?
}

/// What the names of addresses stand for, where a rule is written.
nonisolated struct AddressBook {
    /// Those of the machine the rule protects. Empty for the server itself.
    var own = Firewall()
    /// Those of the whole server.
    var shared = Firewall()

    /// Whether an address is among those a rule speaks of: `192.168.1.0/24`, `10.0.0.1-10.0.0.9`, `dc/bureau`, `+maison`.
    func covers(_ text: String, _ address: AddressRange) -> Guess {
        if text.hasPrefix("+") { return set(named: String(text.dropFirst())).map { covers($0, address) } ?? .unsure }
        if AddressText.isNamed(text) { return alias(named: text).map { covers($0.address, address) } ?? .unsure }
        return text.split(separator: ",").map { part in
            let ends = part.split(separator: "-").compactMap { try? AddressRange($0) }
            guard let first = ends.first, let last = ends.last else { return .unsure }
            if ends.count == 1 { return Guess(first.contains(address)) }
            return Guess(first.bytes.count == address.bytes.count && !address.bytes.lexicographicallyPrecedes(first.bytes) && !last.bytes.lexicographicallyPrecedes(address.bytes))
        }.max() ?? .unsure
    }

    /// The narrowest entry that holds an address decides, which is how one is taken out of a network that is in.
    private func covers(_ set: AddressSet, _ address: AddressRange) -> Guess {
        var narrowest: (length: Int, isExcluded: Bool)?
        for entry in set.entries {
            guard let range = try? AddressRange(alias(named: entry.address)?.address ?? entry.address) else { return .unsure }
            let length = range.prefix ?? .max
            if range.contains(address), length > narrowest?.length ?? -1 { narrowest = (length, entry.isExcluded) }
        }
        return Guess(narrowest?.isExcluded == false)
    }

    /// A name as it is written here, whoever has written it: `bureau` for one of the machine, `dc/bureau` for one of the whole server.
    func spelled(_ text: String) -> String {
        guard AddressText.isNamed(text) else { return text }
        let (mark, name) = (text.hasPrefix("+") ? "+" : "", String(text.trimmingPrefix("+").split(separator: "/").last ?? ""))
        func isKnown(_ scope: String) -> Bool { mark.isEmpty ? alias(named: scope + name) != nil : set(named: scope + name) != nil }
        if !text.hasPrefix(mark + "dc/"), isKnown("guest/") { return mark + name }
        return isKnown("dc/") ? "\(mark)dc/\(name)" : text
    }

    /// The names a rule uses that nobody knows any more: without them it does nothing.
    func namesMissing(in rule: FirewallRule) -> [String] {
        [rule.source, rule.destination].compactMap(\.self).filter(AddressText.isNamed)
            .filter { $0.hasPrefix("+") ? set(named: String($0.dropFirst())) == nil : alias(named: $0) == nil }.map(AddressText.spoken)
    }

    func alias(named text: String) -> FirewallAlias? { find(text) { firewall, name in firewall.aliases.first { $0.name.caseInsensitiveCompare(name) == .orderedSame } } }
    func set(named text: String) -> AddressSet? { find(text) { firewall, name in firewall.addressSets.first { $0.name == name } } }

    /// Proxmox looks in the machine first, unless the name says where it is from: `guest/bureau`, `dc/bureau`.
    private func find<Found>(_ text: String, in look: (Firewall, String) -> Found?) -> Found? {
        let name = String(text.split(separator: "/").last ?? "")
        return (text.hasPrefix("dc/") ? nil : look(own, name)) ?? (text.hasPrefix("guest/") ? nil : look(shared, name))
    }
}

nonisolated extension FirewallRule {
    /// Whether it speaks of something that arrives. All it asks for has to be so.
    func isAbout(_ arrival: Arrival, knowing book: AddressBook) -> Guess {
        var guesses = [isAboutMatter(of: arrival)]
        for (text, address) in [(source, arrival.source), (destination, arrival.destination)] {
            if let text { guesses.append(address.map { book.covers(text, $0) } ?? .unsure) }
        }
        // Whoever knocks takes any port to start from.
        if sourcePort != nil { guesses.append(.unsure) }
        if let card { guesses.append(arrival.card.map { Guess($0 == card) } ?? .unsure) }
        return guesses.min() ?? .yes
    }

    private func isAboutMatter(of arrival: Arrival) -> Guess {
        if let macro { return Service.named(macro).covers(arrival.transport, port: arrival.port) }
        guard let transport else { return .yes }
        let names = ["1": "icmp", "6": "tcp", "17": "udp", "58": "icmpv6", "ipv6-icmp": "icmpv6"]
        guard names[transport] ?? transport == names[arrival.transport] ?? arrival.transport else { return .no }
        guard let destinationPort, let port = arrival.port else { return .yes }
        return PortText.covers(destinationPort, port)
    }
}

nonisolated extension [FirewallRule] {
    /// The rules that are on in one direction, those of a group in the place where it is inserted.
    func unfolded(_ direction: FirewallRule.Direction, with groups: [SecurityGroup]) -> [FirewallRule] {
        filter(\.isOn).flatMap { rule -> [FirewallRule] in
            guard rule.direction == .group else { return rule.direction == direction ? [rule] : [] }
            // Inserted for one card, a group only counts there.
            return groups.first { $0.name == rule.action }?.rules.unfolded(direction, with: []).map { inner in
                var inner = inner
                inner.card = rule.card
                return inner
            } ?? []
        }
    }

    /// The one that decided about something that arrived. `nil` when none did, or when nobody can tell which.
    func decider(of arrival: Arrival, knowing book: AddressBook) -> FirewallRule? {
        for rule in self {
            switch rule.isAbout(arrival, knowing: book) {
            case .yes: return rule
            case .unsure: return nil
            case .no: continue
            }
        }
        return nil
    }
}

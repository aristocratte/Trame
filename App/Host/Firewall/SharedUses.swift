import ProxmoxKit

/// Who uses what the whole server shares: its groups, and the names it gives to addresses.
nonisolated struct SharedUses {
    /// Those whose rules may use them: `home-lab`, `le groupe web`.
    private let users: [(name: String, firewall: Firewall)]
    /// A set can hold an alias.
    private let sets: [AddressSet]
    /// Whether every machine has said what it uses.
    private let isWhole: Bool

    init(host: String, wall: HostWall, guests: [(name: String, firewall: Firewall)], isWhole: Bool = true) {
        users = [(host, Firewall(rules: wall.rules))] + wall.groups.map { ("le groupe \($0.name)", Firewall(rules: $0.rules)) } + guests
        (sets, self.isWhole) = (wall.whole.addressSets, isWhole)
    }

    func users(ofGroup name: String) -> [String] {
        users.filter { $0.firewall.rules.contains { $0.direction == .group && $0.action == name } }.map(\.name)
    }

    /// - Parameter name: `bureau`, or `+maison` for a set.
    func users(ofName name: String) -> [String] {
        let scoped = name.hasPrefix("+") ? "+dc/\(name.dropFirst())" : "dc/\(name)"
        let holders = sets.filter { set in set.entries.contains { [name, scoped].contains($0.address) } }.map { "l’ensemble \($0.name)" }
        return holders + users.filter { user in
            // A name of its own comes before that of the server.
            !user.firewall.rules(using: scoped).isEmpty || !user.firewall.knows(name) && !user.firewall.rules(using: name).isEmpty
        }.map(\.name)
    }

    /// « dans home-lab et le groupe web ». `nil` when nobody uses it.
    static func place(_ users: [String]) -> String? { users.isEmpty ? nil : "dans \(users.formatted(.list(type: .and).locale(.french)))" }

    /// What becomes of them without it. `nil` when nobody uses it.
    func warning(_ users: [String]) -> String? {
        if let place = Self.place(users) { return "Il sert \(place)\u{00A0}: ces règles n’auront plus d’effet." }
        return isWhole ? nil : "Toutes les machines n’ont pas encore dit si elles s’en servent."
    }
}

nonisolated extension Firewall {
    fileprivate func knows(_ name: String) -> Bool {
        name.hasPrefix("+") ? addressSets.contains { "+\($0.name)" == name } : aliases.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }
}

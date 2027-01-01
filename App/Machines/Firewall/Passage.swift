import ProxmoxKit

/// What gets through in one direction, reading the rules in the order Proxmox tries them.
nonisolated struct Passage: Equatable {
    /// What a rule lets through, each once: `SSH`, `TCP 8080`.
    private(set) var accepted: [String] = []
    private(set) var blocked: [String] = []
    /// What becomes of all that no rule is about.
    private(set) var rest: Verdict

    /// All that has to be said in one line, naming so many services at most.
    func summary(naming limit: Int) -> String {
        let (names, start, nothing) = rest == .accept ? (blocked, "Tout sauf ", "Tout") : (accepted, "", "Rien")
        guard !names.isEmpty else { return nothing }
        let others = names.count - limit
        let end = others > 0 ? " et \(others) \(others == 1 ? "autre" : "autres")" : ""
        let summary = start + names.prefix(limit).joined(separator: ", ") + end
        return summary.prefix(1).uppercased() + summary.dropFirst()
    }

    /// How many services `summary` has to choose from.
    var exceptions: Int { (rest == .accept ? blocked : accepted).count }
}

nonisolated extension Passage {
    /// Nothing stands in the way.
    static let free = Passage(rest: .accept)

    /// - Parameter always: who gets through without any rule.
    init(_ direction: FirewallRule.Direction, of firewall: Firewall, byItself always: [String] = []) {
        self.init(accepted: always, rest: Verdict(rawValue: firewall.options[direction == .incoming ? .incomingPolicy : .outgoingPolicy]) ?? .ignore)
        for rule in firewall.rules where rule.isOn && [direction, .group].contains(rule.direction) {
            guard let verdict = rule.verdict else {
                // Its rules belong to the whole cluster, and only Proxmox knows them.
                accepted.append("groupe \(rule.action)")
                continue
            }
            if rule.isAboutEverything {
                rest = verdict
                break
            }
            // « le ping » and « tout TCP » in a sentence, `ping` and `TCP` in a list.
            let subject = rule.place(in: direction).map(AddressText.spoken) ?? String(rule.subject.trimmingPrefix(#/(le|la|tout) /#))
            if verdict == .accept, !accepted.contains(subject) { accepted.append(subject) }
            if verdict != .accept, !blocked.contains(subject) { blocked.append(subject) }
        }
    }
}

nonisolated extension FirewallRule {
    /// For a rule about all that comes from somewhere, or goes there: it goes by that name, « Tout sauf jeux ».
    fileprivate func place(in direction: Direction) -> String? {
        guard macro == nil, transport == nil else { return nil }
        return direction == .incoming ? source ?? destination : destination ?? source
    }
}

nonisolated extension Firewall {
    /// Nothing that starts outside gets in.
    var isClosed: Bool {
        let incoming = Passage(.incoming, of: self)
        return options[.firewallIsOn] && incoming.rest != .accept && incoming.accepted.isEmpty
    }

    /// Rules that never decide anything, because one above them already decides for everything.
    var idleRules: Set<FirewallRule.ID> {
        var decided: Set<FirewallRule.Direction> = []
        var idle: Set<FirewallRule.ID> = []
        for rule in rules where rule.isOn && rule.direction != .group {
            if decided.contains(rule.direction) { idle.insert(rule.id) }
            if rule.isAboutEverything { decided.insert(rule.direction) }
        }
        return idle
    }
}

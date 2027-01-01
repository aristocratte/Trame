import ProxmoxKit

/// Whether the firewall really stands between a machine and its network.
nonisolated enum Protection: Equatable {
    case off
    /// On, and nothing goes through it.
    case powerless
    /// These cards go around it.
    case partial([NetworkCard.ID])
    /// On, and it lets everything in.
    case open
    case full

    init(_ firewall: Firewall, on cards: [NetworkCard]) {
        let around = cards.filter { !$0.hasFirewall }.map(\.id)
        self = if !firewall.options[.firewallIsOn] {
            .off
        } else if firewall.datacenterIsOn == false || around.count == cards.count {
            .powerless
        } else if !around.isEmpty {
            .partial(around)
        } else if Passage(.incoming, of: firewall) == .free {
            .open
        } else {
            .full
        }
    }
}

/// What stands between the rules and any effect, one thing at a time: getting past it is the next thing to press.
nonisolated enum Hurdle: Equatable {
    /// No rule, and the firewall is off.
    case nothingSet
    case isOff
    case noCard
    case noCardBehind(NetworkCard.ID)
    /// Not to be pressed from here: that one also decides who gets into the server itself, and its own page asks first.
    case datacenterIsOff

    /// - Parameters:
    ///   - now: the cards the machine runs with, `nil` until they have been read.
    ///   - next: those it will have once its changes are applied.
    init?(_ firewall: Firewall, now: [NetworkCard]?, next: [NetworkCard]) {
        guard firewall.options[.firewallIsOn] else {
            self = firewall.rules.isEmpty ? .nothingSet : .isOff
            return
        }
        // A card on its way in, or on its way out, is no reason to say anything.
        if let now, !(now + next).contains(where: \.hasFirewall) {
            self = next.first.map { .noCardBehind($0.id) } ?? .noCard
        } else if firewall.datacenterIsOn == false {
            self = .datacenterIsOff
        } else {
            return nil
        }
    }
}

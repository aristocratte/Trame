import ProxmoxKit

/// All that stands between a network and one host, as Proxmox builds it: `enable_host_firewall` in its code.
nonisolated struct HostWall {
    /// Of every host.
    var whole = Firewall()
    var own = Firewall()
    var groups: [SecurityGroup] = []
    /// The network the host stands in, `192.168.1.0/24`. `nil` as long as nobody knows.
    var localNetwork: AddressRange?

    var isUp: Bool { whole.options[.firewallIsOn] && own.options[.hostIsFiltered] }

    /// Those of the host come first, so that they can say otherwise than those of all.
    var rules: [FirewallRule] { own.rules + whole.rules }

    var book: AddressBook { AddressBook(shared: whole) }

    /// Let in whatever the rules say, unless one turns it away. An alias of this name takes the place of the network Proxmox finds.
    var trustedNetwork: AddressRange? { book.alias(named: "local_network").flatMap { try? AddressRange($0.address) } ?? localNetwork }

    /// Whether a new connection gets in.
    func lets(_ arrival: Arrival) -> Guess {
        guard isUp else { return .yes }
        var outcomes: Set<Bool> = []
        for (isAbout, letsIn) in steps(for: arrival) where isAbout != .no {
            outcomes.insert(letsIn)
            // The first that is about it decides.
            if isAbout == .yes { break }
        }
        return outcomes.count == 1 ? Guess(outcomes == [true]) : .unsure
    }

    private func steps(for arrival: Arrival) -> [(isAbout: Guess, letsIn: Bool)] {
        [(isIn("blacklist", arrival), false)]
            + rules.unfolded(.incoming, with: groups).map { ($0.isAbout(arrival, knowing: book), $0.verdict == .accept) }
            + [(min(isTrusted(arrival), isForManagement(arrival)), true), (.yes, whole.options[.incomingPolicy] == Verdict.accept.rawValue)]
    }

    private func isTrusted(_ arrival: Arrival) -> Guess {
        let isNear: Guess = if let trustedNetwork, let source = arrival.source { Guess(trustedNetwork.contains(source)) } else { .unsure }
        return max(isNear, isIn("management", arrival))
    }

    /// Two sets mean something to Proxmox by their names alone.
    private func isIn(_ set: String, _ arrival: Arrival) -> Guess {
        guard book.set(named: set) != nil else { return .no }
        return arrival.source.map { book.covers("+\(set)", $0) } ?? .unsure
    }

    /// Its pages, SSH, the screens of the machines and their moves between hosts.
    private func isForManagement(_ arrival: Arrival) -> Guess {
        let ports: [ClosedRange<Int>] = [22...22, 3128...3128, 5900...5999, 8006...8006, 60000...60050]
        return Guess(arrival.transport == "tcp" && ports.contains { $0.contains(arrival.port ?? -1) })
    }
}

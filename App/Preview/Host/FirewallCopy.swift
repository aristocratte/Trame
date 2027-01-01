import Foundation
import ProxmoxKit

/// The firewall of the copy: off, without any rule, as it is on the server. This Mac comes in through Tailscale.
actor FirewallCopy: ServerFirewallLink {
    private unowned let link: RecordedLink
    private var whole = Firewall()
    private var hosts: [Node.ID: Firewall] = [:]
    private var groups: [SecurityGroup] = []
    private var journals: [FirewallPlace: [FirewallLogEntry]] = [:]

    private static let way = WayIn(source: "100.101.7.12", destination: "100.101.7.1")

    init(beside link: RecordedLink) { self.link = link }

    func firewall(of place: FirewallPlace) async throws(ProxmoxError) -> Firewall {
        var firewall = switch place {
        case .datacenter: whole
        case .host(let node): hosts[node] ?? Firewall()
        case .machine(let machine): try await link.firewall(of: machine)
        case .group(let name): Firewall(rules: groups[try index(of: name)].rules)
        }
        firewall.datacenterIsOn = whole.options[.firewallIsOn]
        return firewall.listed
    }

    /// Nobody else changes this copy: the digests always match.
    func change(_ change: FirewallChange, of place: FirewallPlace, digests: Firewall.Digests) async throws(ProxmoxError) {
        switch place {
        case .machine(let machine): try await link.change(change, of: machine, beside: whole)
        case .datacenter:
            try whole.check(change, beside: whole, isOfMachine: false)
            whole = whole.applying(change)
        case .host(let node):
            var host = hosts[node] ?? Firewall()
            try host.check(change, beside: whole, isOfMachine: false)
            host = host.applying(change)
            hosts[node] = host
        case .group(let name):
            let index = try index(of: name)
            if case .addRule(let rule) = change, rule.direction == .group { throw .invalid("type", "security groups not allowed") }
            let content = Firewall(rules: groups[index].rules)
            try content.check(change, beside: whole, isOfMachine: false)
            groups[index] = SecurityGroup(name: name, comment: groups[index].comment, rules: content.applying(change).rules)
        }
    }

    func firewallMacros() -> [FirewallMacro] { ProxmoxCatalog.macros }

    // Groups

    func securityGroups() -> [SecurityGroup] { groups.sorted { $0.name < $1.name } }

    private func index(of group: String) throws(ProxmoxError) -> Int {
        guard let index = groups.firstIndex(where: { $0.name == group }) else { throw .rejected("no such security group '\(group)'") }
        return index
    }

    func addSecurityGroup(_ name: String, comment: String) throws(ProxmoxError) {
        if groups.contains(where: { $0.name == name }) { throw .invalid("group", "Security group '\(name)' already exists") }
        groups.append(SecurityGroup(name: name, comment: comment.isEmpty ? nil : comment))
    }

    func renameSecurityGroup(_ old: String, to name: String, comment: String) async throws(ProxmoxError) {
        let index = try index(of: old)
        if old != name, groups.contains(where: { $0.name == name }) { throw .invalid("group", "Security group '\(name)' does already exist") }
        groups[index] = SecurityGroup(name: name, comment: comment.isEmpty ? nil : comment, rules: groups[index].rules)
        whole.rules.rename(old, to: name)
        for node in hosts.keys { hosts[node]?.rules.rename(old, to: name) }
        await link.renameGroup(old, to: name)
    }

    func removeSecurityGroup(_ name: String) throws(ProxmoxError) { groups.remove(at: try index(of: name)) }

    // The door

    func wayIn() -> WayIn? { Self.way }
    func hostAddresses() -> [Node.ID: String] { ["aris": "192.168.1.125"] }

    func raiseFirewall(watchedBy nodes: [Node.ID], isRehearsed: Bool) async -> FirewallRaising {
        try? await Task.sleep(for: .seconds(2 * link.book.pace))
        var wall = wall(of: nodes.first ?? "")
        wall.whole.options[.firewallIsOn] = true
        guard wall.lets(Doorstep(Self.way, localNetwork: wall.localNetwork).arrival(at: .pages)) != .no else { return .shutUsOut }
        whole = wall.whole
        return .isUp
    }

    private func wall(of node: Node.ID) -> HostWall {
        HostWall(whole: whole, own: hosts[node] ?? Firewall(), groups: groups, localNetwork: try? AddressRange("192.168.1.0/24"))
    }

    // The journal

    /// Those who try the doors of a house, one after the other.
    private static let visitors: [(source: String, transport: String, port: Int?)] = [
        ("192.168.1.50", "tcp", 3389), ("192.168.1.74", "udp", 5353), ("192.168.1.50", "tcp", 3389), ("192.168.1.20", "icmp", nil), ("192.168.1.50", "tcp", 8080), ("192.168.1.20", "tcp", 22),
    ]

    /// Somebody comes each time it is read, and a line says so when he is turned away.
    func firewallLog(of place: FirewallPlace, after line: Int?) async throws(ProxmoxError) -> FirewallLog {
        var journal = journals[place] ?? []
        for visitor in line == nil && journal.isEmpty ? Self.visitors : [Self.visitors[journal.count % Self.visitors.count]] {
            if let entry = try await refusal(of: visitor, at: place, line: journal.count + 1) { journal.append(entry) }
        }
        journals[place] = journal
        return FirewallLog(entries: journal.filter { $0.id > line ?? 0 }, end: journal.count)
    }

    private func refusal(of visitor: (source: String, transport: String, port: Int?), at place: FirewallPlace, line: Int) async throws(ProxmoxError) -> FirewallLogEntry? {
        let own = try await firewall(of: place)
        guard whole.options[.firewallIsOn], own.options[.incomingLog] != "nolog" else { return nil }
        let (wall, chain, destination): (HostWall, String, String) = switch place {
        case .host(let node): (self.wall(of: node), "PVEFW-HOST-IN", "192.168.1.125")
        // Behind its own firewall, a machine has nothing to do with the rules of the hosts.
        case .machine(let machine): (HostWall(whole: own, groups: groups), "veth\(machine.id)i0-IN", "192.168.1.120")
        case .datacenter, .group: throw .rejected("no journal there")
        }
        let arrival = Arrival(source: try? AddressRange(visitor.source), destination: try? AddressRange(destination), transport: visitor.transport, port: visitor.port)
        guard wall.lets(arrival) == .no else { return nil }
        let rule = wall.rules.unfolded(.incoming, with: groups).decider(of: arrival, knowing: wall.book)
        // A rule only writes when it is told to.
        guard rule == nil || rule?.log != nil else { return nil }
        return FirewallLogEntry(
            id: line, date: .now, chain: chain, action: rule?.action ?? wall.whole.options[.incomingPolicy], isByPolicy: rule == nil, source: visitor.source,
            destination: destination, transport: visitor.transport, destinationPort: visitor.port
        )
    }
}

nonisolated extension [FirewallRule] {
    fileprivate mutating func rename(_ old: String, to name: String) {
        for index in indices where self[index].direction == .group && self[index].action == old { self[index].action = name }
    }
}

extension RecordedLink {
    /// For rules that also use the names of the whole server.
    fileprivate func change(_ change: FirewallChange, of machine: Machine, beside shared: Firewall) throws(ProxmoxError) {
        var copy = try server.machine(machine.id, machine.kind)
        try copy.firewall.check(change, beside: shared)
        copy.firewall = copy.firewall.applying(change)
        server.machines[machine.id] = copy
    }

    fileprivate func renameGroup(_ old: String, to name: String) {
        for id in server.machines.keys { server.machines[id]?.firewall.rules.rename(old, to: name) }
    }
}

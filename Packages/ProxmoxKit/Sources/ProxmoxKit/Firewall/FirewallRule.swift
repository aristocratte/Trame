public struct FirewallRule: Hashable, Sendable, Identifiable {
    /// Its place in the list, from 0. Proxmox knows a rule by nothing else.
    public var id: Int
    public var direction: Direction
    /// `ACCEPT`, `DROP`, `REJECT`, or the name of a security group.
    public var action: String
    public var isOn: Bool
    /// A ready-made service: `SSH`, `HTTPS`. Sets the protocol and the ports.
    public var macro: String?
    /// `tcp`, `udp`, `icmp`…
    public var transport: String?
    /// An address, a network, a range, an alias or `+set`. `nil`: anywhere.
    public var source: String?
    /// `22`, `8000:8100`, `80,443`.
    public var sourcePort: String?
    public var destination: String?
    public var destinationPort: String?
    /// `net0`, or `vmbr0` for a host. `nil`: every one.
    public var card: String?
    /// `info`, `warning`… `nil`: nothing is logged.
    public var log: String?
    public var comment: String?
    /// `echo-request`: the only message let through, or stopped. Means something for ICMP alone.
    public var icmpType: String?

    public enum Direction: String, Hashable, Sendable, CaseIterable {
        case incoming = "in"
        case outgoing = "out"
        /// What a host only hands on, from one of its networks to another. Only the firewall made with nftables looks at it.
        case forwarded = "forward"
        /// A security group of the cluster, inserted whole.
        case group
    }

    public init(
        id: Int = 0, direction: Direction = .incoming, action: String = "ACCEPT", isOn: Bool = true, macro: String? = nil, transport: String? = nil,
        source: String? = nil, sourcePort: String? = nil, destination: String? = nil, destinationPort: String? = nil,
        card: String? = nil, log: String? = nil, comment: String? = nil, icmpType: String? = nil
    ) {
        self.id = id
        self.direction = direction
        self.action = action
        self.isOn = isOn
        self.macro = macro
        self.transport = transport
        self.source = source
        self.sourcePort = sourcePort
        self.destination = destination
        self.destinationPort = destinationPort
        self.card = card
        self.log = log
        self.comment = comment
        self.icmpType = icmpType
    }
}

extension FirewallRule {
    /// What a rule can do without, under the name Proxmox gives it.
    private static var optionalFields: [(name: String, field: WritableKeyPath<FirewallRule, String?>)] {
        [
            ("macro", \.macro), ("proto", \.transport), ("source", \.source), ("sport", \.sourcePort), ("dest", \.destination),
            ("dport", \.destinationPort), ("iface", \.card), ("log", \.log), ("comment", \.comment), ("icmp-type", \.icmpType),
        ]
    }

    init(entry: Payload) throws(ProxmoxError) {
        let type: String = try entry["type"].decode()
        guard let direction = Direction(rawValue: type) else { throw .unexpectedResponse("\(entry.path).type: unknown direction \"\(type)\"") }
        self.init(id: try entry["pos"].decode(), direction: direction, action: try entry["action"].decode(), isOn: try entry["enable"].decodeIfPresent() ?? false)
        for (name, field) in Self.optionalFields { self[keyPath: field] = try entry[name].decodeIfPresent() }
        // Written down or not, nothing is logged.
        if log == "nolog" { log = nil }
    }

    /// A rule that replaces another also names what it does without, or the old values stay.
    func parameters(replacing: Bool) -> Parameters {
        var parameters: Parameters = ["type": direction.rawValue, "action": action, "enable": isOn ? "1" : "0"]
        for (name, field) in Self.optionalFields { parameters[name] = value(of: field) }
        let absent = Self.optionalFields.map(\.name).filter { parameters[$0] == nil }
        if replacing, !absent.isEmpty { parameters["delete"] = absent.joined(separator: ",") }
        return parameters
    }

    /// An emptied text field is not set, and neither is a kind of ICMP message once the rule is about something else.
    private func value(of field: KeyPath<FirewallRule, String?>) -> String? {
        if field == \.icmpType, !["icmp", "icmpv6", "ipv6-icmp"].contains(transport) { return nil }
        return self[keyPath: field].flatMap { $0.isEmpty ? nil : $0 }
    }
}

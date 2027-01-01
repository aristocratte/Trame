import ProxmoxKit

/// The ways into a host from afar.
nonisolated enum Door: Int, CaseIterable, Identifiable {
    case pages = 8006
    case shell = 22

    var id: Int { rawValue }
}

/// Where this Mac stands in front of the server.
nonisolated struct Doorstep: Equatable {
    /// The address the server sees. `nil` when nobody can tell from here: a router or a proxy on the way puts its own in its place.
    let visitor: AddressRange?
    let server: AddressRange?

    init(_ way: WayIn?, localNetwork: AddressRange?) {
        let ends = [way?.source, way?.destination].compactMap { $0.flatMap { try? AddressRange($0) } }
        let isDirect = ends.count == 2 && (ends.allSatisfy(\.isTailscale) || localNetwork.map { ends.allSatisfy($0.contains) } == true)
        (visitor, server) = isDirect ? (ends[0], ends[1]) : (nil, nil)
    }

    func arrival(at door: Door) -> Arrival {
        Arrival(source: visitor, destination: server, port: door.rawValue, card: visitor?.isTailscale == true ? "tailscale0" : nil)
    }
}

nonisolated extension AddressRange {
    /// Every device of the person, whatever the network it is on.
    fileprivate static let tailscale = ["100.64.0.0/10", "fd7a:115c:a1e0::/48"].compactMap { try? AddressRange($0) }

    var isTailscale: Bool { Self.tailscale.contains { $0.contains(self) } }
}

/// Who gets in once the firewall is up.
nonisolated enum Opening: Hashable, Identifiable {
    /// The local network, and those the rules speak of already.
    case asWritten
    case tailscale(AddressRange)
    case thisMac(AddressRange)
    case everybody

    var id: Self { self }

    /// The rule that has to be added: the pages of the server and SSH, for whoever it is.
    var rule: FirewallRule? {
        let (source, comment): (AddressRange?, String?) = switch self {
        case .asWritten: (nil, nil)
        case .tailscale(let range): (range, "Tailscale")
        case .thisMac(let address): (address, "Ce Mac")
        case .everybody: (nil, "Accès au serveur")
        }
        guard let comment else { return nil }
        let ports = Door.allCases.map(\.rawValue).sorted().map(String.init).joined(separator: ",")
        return FirewallRule(transport: "tcp", source: source?.text, destinationPort: ports, comment: comment)
    }
}

nonisolated extension Opening {
    /// Those that would not shut this Mac out, from the narrowest to the widest.
    static func offered(at doorstep: Doorstep, through wall: HostWall) -> [Opening] {
        let tailscale = AddressRange.tailscale.first { range in doorstep.visitor.map(range.contains) ?? false } ?? AddressRange.tailscale.first
        let mac = doorstep.visitor.flatMap { visitor in wall.trustedNetwork?.contains(visitor) == true ? nil : visitor }
        let isOpen = wall.raised(letting: .asWritten).lets(doorstep.arrival(at: .pages)) == .yes
        return [.asWritten, mac.map(thisMac), tailscale.map(Opening.tailscale), .everybody].compactMap(\.self).filter { opening in
            // The same rule further down says nothing more, unless another above it turns everybody away.
            let isWritten = isOpen && opening.rule.map(wall.alreadySays) == true
            return !isWritten && wall.raised(letting: opening).lets(doorstep.arrival(at: .pages)) != .no
        }
    }

    /// Chosen beforehand: the narrowest that surely lets this Mac in, with all the devices of the person rather than this one alone.
    static func advised(at doorstep: Doorstep, through wall: HostWall) -> Opening {
        let sure = offered(at: doorstep, through: wall).filter { wall.raised(letting: $0).lets(doorstep.arrival(at: .pages)) == .yes }
        return sure.first { if case .thisMac = $0 { false } else { true } } ?? sure.first ?? .everybody
    }
}

nonisolated extension HostWall {
    /// As it will be, with the rule on top that lets somebody in.
    func raised(letting opening: Opening) -> HostWall {
        var wall = self
        wall.whole.options[.firewallIsOn] = true
        if let rule = opening.rule { wall.whole = wall.whole.applying(.addRule(rule)) }
        return wall
    }

    fileprivate func alreadySays(_ rule: FirewallRule) -> Bool {
        whole.rules.contains { ($0.isOn, $0.verdict, $0.source, $0.transport, $0.destinationPort) == (true, .accept, rule.source, rule.transport, rule.destinationPort) }
    }
}

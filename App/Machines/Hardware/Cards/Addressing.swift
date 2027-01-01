import ProxmoxKit

/// How a container gets its address for one version of IP, while that is being chosen.
nonisolated struct Addressing: Hashable, Sendable {
    enum Mode: Hashable, Sendable {
        /// The network gives it.
        case dhcp
        /// Made up from what the network announces: SLAAC. Only for IPv6.
        case automatic
        case fixed
        /// Proxmox sets nothing up.
        case none
    }

    let version: IPVersion
    var mode: Mode
    /// Both are kept while another mode is tried.
    var address = ""
    var gateway = ""
    /// How no address was written: nothing at all, or `manual`.
    private var absence = ""

    init(_ version: IPVersion, of card: PartDraft) {
        self.version = version
        let written = card[version.address(of: card.slot, in: .container)]
        gateway = card[version.gateway(of: card.slot, in: .container)]
        switch written {
        case "dhcp": mode = .dhcp
        case "auto": mode = .automatic
        case "", "manual": (mode, absence) = (.none, written)
        default: (mode, address) = (.fixed, written)
        }
    }

    func write(in card: inout PartDraft) {
        let text = switch mode {
        case .dhcp: "dhcp"
        case .automatic: "auto"
        case .fixed: address
        case .none: absence
        }
        card[version.address(of: card.slot, in: .container)] = text
        card[version.gateway(of: card.slot, in: .container)] = mode == .fixed ? gateway : ""
    }

    var isAcceptable: Bool {
        mode != .fixed || version.check(address: address) == .valid && version.check(host: gateway).isAcceptable
    }

    /// A gateway that the machine cannot reach directly is allowed, and nearly always a mistake.
    var hasDistantGateway: Bool {
        guard version == .four, let network = IPv4Network(address), version.check(host: gateway) == .valid else { return false }
        return !network.contains(gateway)
    }
}

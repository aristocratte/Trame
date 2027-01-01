import ProxmoxKit

/// How a card is given its address, for one version of IP: by Proxmox in a container, by cloud-init in a virtual machine.
nonisolated enum CardAddress: Hashable, Sendable {
    /// Asked of the network.
    case dhcp
    /// Made up from what the network announces: SLAAC. IPv6 only.
    case automatic
    /// `192.168.1.5/24`, and the way out of the network when there is one.
    case fixed(String, gateway: String)
    case none

    init(_ version: IPVersion, of slot: String, of kind: Machine.Kind, in configuration: Configuration) {
        switch configuration[version.address(of: slot, in: kind)] {
        case "", "manual": self = .none
        case "dhcp": self = .dhcp
        case "auto": self = .automatic
        case let address: self = .fixed(address, gateway: configuration[version.gateway(of: slot, in: kind)])
        }
    }
}

extension MachineFile {
    /// Proxmox refuses a gateway without a fixed address.
    func write(_ address: CardAddress, _ version: IPVersion, of slot: String, of kind: Machine.Kind) {
        let (text, gateway) = switch address {
        case .dhcp: ("dhcp", "")
        case .automatic: ("auto", "")
        case .fixed(let address, let gateway): (address, gateway)
        case .none: ("", "")
        }
        self[version.address(of: slot, in: kind)] = text
        self[version.gateway(of: slot, in: kind)] = gateway
    }
}

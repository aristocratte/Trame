import Foundation

/// A network interface of a host: a card that is really there, or something built on cards.
public struct HostInterface: Hashable, Sendable, Identifiable {
    /// `vmbr0`, `eno1`, `bond0`, `eno1.10`
    public let name: String
    public let kind: Kind
    /// Up right now, whatever is about to change.
    public let isActive: Bool
    public var startsWithHost = true
    /// `192.168.1.125/24`. Empty: none.
    public var address = ""
    public var gateway = ""
    public var address6 = ""
    public var gateway6 = ""
    /// `nil`: 1500.
    public var mtu: Int?
    public var comment = ""

    /// Of a bridge: the cards that lead out of the host.
    public var ports: [String] = []
    /// Of a bridge: whether each machine can be on a VLAN of its own.
    public var isVLANAware = false
    /// Those it lets through: `2-4094`. Empty: all of them.
    public var vlans = ""

    /// Of a bond: the cards that work as one.
    public var members: [String] = []
    /// `active-backup`, `802.3ad`…
    public var mode = "active-backup"
    /// For `balance-xor` and `802.3ad`: `layer2`, `layer2+3`, `layer3+4`. Empty: `layer2`.
    public var hashPolicy = ""
    /// For `active-backup`: the member that works as long as it can.
    public var primary = ""

    /// Of a VLAN: what it is on, and its number. A name like `eno1.10` already says both.
    public var parent = ""
    public var tag: Int?

    public var id: String { name }

    public enum Kind: Hashable, Sendable {
        case card, bridge, bond, vlan
        /// `OVSBridge`, `alias`… : read, and left alone.
        case other(String)

        init(type: String) {
            self = switch type {
            case "eth": .card
            case "bridge": .bridge
            case "bond": .bond
            case "vlan": .vlan
            default: .other(type)
            }
        }

        var type: String {
            switch self {
            case .card: "eth"
            case .bridge: "bridge"
            case .bond: "bond"
            case .vlan: "vlan"
            case .other(let type): type
            }
        }
    }

    public init(_ kind: Kind, named name: String, isActive: Bool = false) { (self.kind, self.name, self.isActive) = (kind, name, isActive) }
}

/// The interfaces of a host as they are written, and what is written but not in use yet.
public struct HostNetwork: Hashable, Sendable {
    public var interfaces: [HostInterface]
    /// The difference between the two, as `diff` shows it. `nil` when everything written is in use.
    public var pending: String?

    public init(interfaces: [HostInterface], pending: String?) { (self.interfaces, self.pending) = (interfaces, pending) }
}

extension ProxmoxClient {
    public func network(of node: Node.ID) async throws(ProxmoxError) -> HostNetwork {
        let answer = try await api.envelope(.get, ["nodes", node, "network"])
        let changes: String? = try answer["changes"].decodeIfPresent()
        return HostNetwork(
            interfaces: try answer["data"].elements().map(HostInterface.init(entry:)).sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard)),
            pending: changes.flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    /// Only writes it down: nothing changes on the network before `applyNetwork`.
    public func add(_ interface: HostInterface, on node: Node.ID) async throws(ProxmoxError) {
        var parameters: Parameters = ["iface": interface.name, "type": interface.kind.type]
        for (name, value) in interface.options.sorted(by: { $0.key < $1.key }) { parameters[name] = value }
        try await api.call(.post, ["nodes", node, "network"], parameters)
    }

    public func change(_ interface: HostInterface, to new: HostInterface, on node: Node.ID) async throws(ProxmoxError) {
        let (old, options) = (interface.options, new.options)
        // Proxmox works out how an address is given from what it is sent: all that stays goes along.
        var parameters: Parameters = ["type": new.kind.type]
        for (name, value) in options.sorted(by: { $0.key < $1.key }) { parameters[name] = value }
        parameters["delete"] = Set(old.keys.filter { options[$0] == nil }).listed
        try await api.call(.put, ["nodes", node, "network", interface.name], parameters)
    }

    public func remove(_ interface: HostInterface, from node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["nodes", node, "network", interface.name])
    }

    /// Puts to use all that has been written.
    public func applyNetwork(of node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.put, ["nodes", node, "network"]).decode())
    }

    /// Goes back to what is in use.
    public func revertNetwork(of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["nodes", node, "network"])
    }
}

extension HostInterface {
    init(entry: Payload) throws(ProxmoxError) {
        self.init(Kind(type: try entry["type"].decode()), named: try entry["iface"].decode(), isActive: try entry["active"].decodeIfPresent() ?? false)
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        startsWithHost = try entry["autostart"].decodeIfPresent() ?? false
        (address, gateway) = (try text("cidr"), try text("gateway"))
        (address6, gateway6) = (try text("cidr6"), try text("gateway6"))
        mtu = try entry["mtu"].decodeIfPresent()
        // It ends with a new line that nobody typed.
        comment = try text("comments").trimmingCharacters(in: .whitespacesAndNewlines)
        ports = try text("bridge_ports").split(separator: " ").map(String.init)
        isVLANAware = try entry["bridge_vlan_aware"].decodeIfPresent() ?? false
        vlans = try text("bridge_vids")
        members = try text("slaves").split(separator: " ").map(String.init)
        if let mode: String = try entry["bond_mode"].decodeIfPresent() { self.mode = mode }
        (hashPolicy, primary) = (try text("bond_xmit_hash_policy"), try text("bond-primary"))
        (parent, tag) = (try text("vlan-raw-device"), try entry["vlan-id"].decodeIfPresent())
    }

    /// Those that say something, by the names of Proxmox.
    var options: [String: String] {
        var options = ["cidr": address, "gateway": gateway, "cidr6": address6, "gateway6": gateway6, "comments": comment]
        options["autostart"] = startsWithHost ? "1" : nil
        options["mtu"] = mtu.map(String.init)
        switch kind {
        case .bridge:
            options["bridge_ports"] = ports.joined(separator: " ")
            options["bridge_vlan_aware"] = isVLANAware ? "1" : nil
            options["bridge_vids"] = isVLANAware ? vlans : nil
        case .bond:
            options["slaves"] = members.joined(separator: " ")
            options["bond_mode"] = mode
            options["bond_xmit_hash_policy"] = ["balance-xor", "802.3ad"].contains(mode) ? hashPolicy : nil
            options["bond-primary"] = mode == "active-backup" ? primary : nil
        case .vlan where !name.contains("."):
            options["vlan-raw-device"] = parent
            options["vlan-id"] = tag.map(String.init)
        case .card, .vlan, .other: break
        }
        return options.filter { !$0.value.isEmpty }
    }
}

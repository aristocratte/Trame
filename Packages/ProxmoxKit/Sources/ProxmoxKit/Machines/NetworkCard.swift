import Network

/// A network card Proxmox gave to a machine.
public struct NetworkCard: Hashable, Sendable, Identifiable {
    /// Its slot: `net0`.
    public let id: String
    /// `eth0` inside a container, or the model a virtual machine sees: `virtio`.
    public let name: String
    /// `nil` until Proxmox has made one up.
    public let hardwareAddress: String?
    public let bridge: String?
    public let vlan: Int?
    public let hasFirewall: Bool
    public let isUnplugged: Bool
    /// `dhcp`, or `192.168.1.74/24`. `nil` when Proxmox leaves it to the machine.
    public let assignedAddress: String?

    public init(
        id: String, name: String, hardwareAddress: String?, bridge: String?, vlan: Int?, hasFirewall: Bool, isUnplugged: Bool = false, assignedAddress: String?
    ) {
        self.id = id
        self.name = name
        self.hardwareAddress = hardwareAddress
        self.bridge = bridge
        self.vlan = vlan
        self.hasFirewall = hasFirewall
        self.isUnplugged = isUnplugged
        self.assignedAddress = assignedAddress
    }
}

extension Configuration {
    public func networkCards(in kind: Machine.Kind) -> [NetworkCard] {
        slots(of: "net").map { slot in
            func filled(_ setting: Setting<String>) -> String? {
                let value = self[setting]
                return value.isEmpty ? nil : value
            }
            let address = filled(.address(of: slot, in: kind))
            return NetworkCard(
                id: slot,
                name: kind == .container ? filled(.cardName(of: slot)) ?? slot : self[.cardModel(of: slot)],
                hardwareAddress: filled(.hardwareAddress(of: slot, in: kind)),
                bridge: filled(.bridge(of: slot)), vlan: self[.vlan(of: slot)],
                hasFirewall: self[.hasFirewall(slot)], isUnplugged: self[.isUnplugged(slot)],
                assignedAddress: address == "manual" ? nil : address
            )
        }
    }
}

extension NetworkCard {
    /// A virtual machine's card names its model by its hardware address, `virtio=BC:24:11:4A:7E:BB`, or says `model=virtio`, or just `virtio`.
    static func model(in fields: Fields) -> (name: String, address: String?)? {
        if let name = fields["model"] ?? fields.main { return (name, fields["macaddr"]) }
        return fields.names.first { isModel($0, in: fields) }.map { ($0, fields[$0]) }
    }

    /// Writes the model and the address the way Proxmox does, ahead of everything else.
    static func setModel(_ name: String, address: String?, in fields: inout Fields) {
        for name in ["model", "macaddr"] + fields.names.filter({ isModel($0, in: fields) }) { fields[name] = nil }
        fields.main = nil
        if let address, !address.isEmpty { fields.lead(with: address, named: name) } else { fields.lead(with: name) }
    }

    /// One of those known, whose address may be half typed, or anything that has a hardware address for a value.
    private static func isModel(_ name: String, in fields: Fields) -> Bool {
        models.contains(name) || name != "macaddr" && fields[name]?.wholeMatch(of: /[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}/) != nil
    }

    private static let models: Set = [
        "e1000", "e1000-82540em", "e1000-82544gc", "e1000-82545em", "e1000e", "i82551", "i82557b", "i82559er",
        "ne2k_isa", "ne2k_pci", "pcnet", "rtl8139", "virtio", "vmxnet3",
    ]
}

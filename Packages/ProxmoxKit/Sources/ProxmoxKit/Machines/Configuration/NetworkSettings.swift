// What can be set on one network card, whose slot is given: `net0`.

extension Setting where Value == String {
    /// `vmbr0`. Empty: plugged into nothing.
    public static func bridge(of slot: String) -> Setting { Setting(slot, .field("bridge"), fallback: "", spelled: .text) }
    /// VLANs that pass through: `10;20;100-110`.
    public static func trunks(of slot: String) -> Setting {
        Setting(slot, .field("trunks"), fallback: "", spelled: Spelling(read: { $0 }, write: { $0.isEmpty ? nil : $0.replacing(",", with: ";") }))
    }

    /// `virtio`, `e1000`, `vmxnet3`… Virtual machines only, and the first thing to set on a new card.
    public static func cardModel(of slot: String) -> Setting {
        Setting(
            id: "\(slot).model", option: slot, fallback: "virtio",
            read: { NetworkCard.model(in: Fields($0[slot] ?? ""))?.name ?? "virtio" },
            write: { model, configuration in
                configuration.edit(slot) { fields, _ in
                    NetworkCard.setModel(model.isEmpty ? "virtio" : model, address: NetworkCard.model(in: fields)?.address, in: &fields)
                }
            }
        )
    }

    /// `BC:24:11:6D:21:59`. Empty: Proxmox makes one up.
    public static func hardwareAddress(of slot: String, in kind: Machine.Kind) -> Setting {
        if kind == .container { return Setting(slot, .field("hwaddr"), fallback: "", spelled: .text) }
        return Setting(
            id: "\(slot).macaddr", option: slot, fallback: "",
            read: { NetworkCard.model(in: Fields($0[slot] ?? ""))?.address ?? "" },
            write: { address, configuration in
                configuration.edit(slot) { fields, _ in
                    NetworkCard.setModel(NetworkCard.model(in: fields)?.name ?? "virtio", address: address, in: &fields)
                }
            }
        )
    }

    /// `eth0`: its name inside a container, which has to have one.
    public static func cardName(of slot: String) -> Setting { Setting(slot, .field("name"), fallback: "", spelled: .text) }

    /// `dhcp`, `manual` or `192.168.1.74/24`. For a virtual machine, cloud-init applies it and knows no `manual`. Empty: nothing is set.
    public static func address(of slot: String, in kind: Machine.Kind) -> Setting { Setting(addressing(slot, kind), .field("ip"), fallback: "", spelled: .text) }
    /// Only sent with a fixed address.
    public static func gateway(of slot: String, in kind: Machine.Kind) -> Setting { Setting(addressing(slot, kind), .field("gw"), fallback: "", spelled: .text) }
    /// `dhcp`, `auto`, `manual` or `2001:db8::5/64`.
    public static func address6(of slot: String, in kind: Machine.Kind) -> Setting { Setting(addressing(slot, kind), .field("ip6"), fallback: "", spelled: .text) }
    public static func gateway6(of slot: String, in kind: Machine.Kind) -> Setting { Setting(addressing(slot, kind), .field("gw6"), fallback: "", spelled: .text) }

    private static func addressing(_ slot: String, _ kind: Machine.Kind) -> String {
        kind == .container ? slot : "ipconfig\(slot.dropFirst(3))"
    }
}

extension Setting where Value == Bool {
    public static func hasFirewall(_ slot: String) -> Setting { Setting(slot, .field("firewall"), fallback: false, spelled: .flag) }
    /// As if the cable had been pulled.
    public static func isUnplugged(_ slot: String) -> Setting { Setting(slot, .field("link_down"), fallback: false, spelled: .flag) }
    /// The host sets the address of the card, for a container that cannot do it itself. Containers only, Proxmox VE 9.1 and later.
    public static func isAddressedByHost(_ slot: String) -> Setting { Setting(slot, .field("host-managed"), fallback: false, spelled: .flag) }
}

extension Setting where Value == Int? {
    /// 1 to 4094.
    public static func vlan(of slot: String) -> Setting { Setting(slot, .field("tag"), fallback: nil, spelled: .maybe) }
    /// `nil`: that of the bridge. On a virtual machine, for `virtio` cards only.
    public static func mtu(of slot: String) -> Setting { Setting(slot, .field("mtu"), fallback: nil, spelled: .maybe) }
    /// Virtual machines only.
    public static func queues(of slot: String) -> Setting { Setting(slot, .field("queues"), fallback: nil, spelled: .maybe) }
}

extension Setting where Value == Double? {
    /// Megabytes per second.
    public static func rate(of slot: String) -> Setting { Setting(slot, .field("rate"), fallback: nil, spelled: .limit) }
}

import ProxmoxKit

/// The cards a virtual machine can believe it has, the usual ones first.
nonisolated enum CardModel {
    static let choices = [
        Choice("virtio", "VirtIO"), Choice("e1000", "Intel E1000"), Choice("e1000e", "Intel E1000E"), Choice("rtl8139", "Realtek RTL8139"),
        Choice("vmxnet3", "VMware vmxnet3"), Choice("e1000-82540em", "Intel 82540EM"), Choice("e1000-82544gc", "Intel 82544GC"),
        Choice("e1000-82545em", "Intel 82545EM"), Choice("i82551", "Intel 82551"), Choice("i82557b", "Intel 82557B"), Choice("i82559er", "Intel 82559ER"),
        Choice("pcnet", "AMD PCnet"), Choice("ne2k_pci", "NE2000 PCI"), Choice("ne2k_isa", "NE2000 ISA"),
    ]

    static func title(_ model: String) -> String {
        choices.first { $0.value == model }?.title ?? model
    }

    /// That of the cards already there. Without any, one that the system inside knows without a driver.
    static func usual(in configuration: Configuration) -> String {
        configuration.networkCards(in: .virtualMachine).first?.name ?? (configuration[.system].hasPrefix("l2") ? "virtio" : "e1000")
    }
}

/// A network card in the words of whoever uses the machine.
nonisolated struct CardIdentity: Hashable {
    let title: String
    /// Its slot, what it is plugged into, and what is set in an unusual way.
    let facts: [String]
    let address: Address?

    struct Address: Hashable {
        let main: String
        var note: String?
    }

    /// - Parameter found: The addresses the machine answers to, when it has no other card.
    init(_ card: NetworkCard, of kind: Machine.Kind, in configuration: Configuration, found: [String]) {
        let slot = card.id
        title = kind == .container ? card.name : "Carte \(CardModel.title(card.name))"

        var facts = [slot, card.bridge ?? "Aucun pont"]
        if card.isUnplugged { facts.append("Câble débranché") }
        if let vlan = card.vlan { facts.append("VLAN \(vlan)") }
        let trunks = configuration[.trunks(of: slot)]
        if !trunks.isEmpty { facts.append("VLAN admis \(trunks.replacing(";", with: ", "))") }
        if let rate = configuration[.rate(of: slot)] { facts.append("\(Amount.number(rate))\u{00A0}Mo/s au plus") }
        if let size = configuration[.mtu(of: slot)] { facts.append(size == 1 ? "MTU du pont" : "MTU \(size)") }
        if let queues = configuration[.queues(of: slot)], queues > 1 { facts.append("\(queues) files") }
        self.facts = facts

        address = Address(
            four: configuration[.address(of: slot, in: kind)], six: configuration[.address6(of: slot, in: kind)],
            gateway: configuration[.gateway(of: slot, in: kind)], found: found.first
        )
    }
}

extension CardIdentity.Address {
    /// What was asked for, and what the network gave when that is known.
    nonisolated fileprivate init?(four: String, six: String, gateway: String, found: String?) {
        let sixth: String? = switch six {
        case "", "manual": nil
        case "dhcp": "IPv6 par DHCP"
        case "auto": "IPv6 par SLAAC"
        default: six
        }
        switch four {
        case "", "manual":
            guard let main = found ?? sixth else { return nil }
            self.init(main: main, note: found == nil ? nil : sixth)
        case "dhcp":
            self.init(main: found ?? "DHCP", note: [found == nil ? nil : "DHCP", sixth].compactMap(\.self).joined(separator: ", ").nonEmpty)
        default:
            self.init(main: four, note: sixth ?? gateway.nonEmpty.map { "Passerelle \($0)" } ?? "Fixe")
        }
    }
}

extension String {
    nonisolated fileprivate var nonEmpty: String? { isEmpty ? nil : self }
}

extension TypingCheck {
    /// The name of a card inside a container. Linux has room for fifteen characters.
    nonisolated static func cardName(_ text: String, besides others: [String]) -> TypingCheck {
        if text.isEmpty { return .unfinished("La carte a besoin d’un nom, comme eth0") }
        if text.contains(where: { !$0.isASCII || !($0.isLetter || $0.isNumber || "-_.".contains($0)) }) { return .wrong("Des lettres sans accent, des chiffres, - _ et .") }
        if text.count > 15 { return .wrong("Quinze caractères au plus") }
        return others.contains(text) ? .wrong("Une autre carte s’appelle déjà \(text)") : .valid
    }
}

import ProxmoxKit

extension HostInterface {
    var symbol: String {
        switch kind {
        case .card: "cable.connector"
        case .bridge: "point.3.connected.trianglepath.dotted"
        case .bond: "link"
        case .vlan: "tag"
        case .other: "network"
        }
    }

    /// What it is, in a word.
    var nature: String {
        switch kind {
        case .card: "Carte réseau"
        case .bridge: "Pont"
        case .bond: "Agrégat"
        case .vlan: "VLAN"
        case .other(let type): type
        }
    }

    /// Before it has a name.
    var newcomer: String {
        switch kind {
        case .bridge: "Nouveau pont"
        case .bond: "Nouvel agrégat"
        case .vlan: "Nouveau VLAN"
        case .card, .other: "Nouvelle interface"
        }
    }

    var addresses: [String] { [address, address6].filter { !$0.isEmpty } }
}

nonisolated extension HostNetwork {
    /// Every name that is taken.
    var names: Set<String> { Set(interfaces.map(\.name)) }

    /// `vmbr2`
    func freeName(_ family: String) -> String { (0...).lazy.map { "\(family)\($0)" }.first { !names.contains($0) } ?? family }

    /// What a bridge or a bond could be built on: nothing else holds it already.
    func free(for interface: HostInterface) -> [String] {
        let held = Set(interfaces.filter { $0.name != interface.name }.flatMap { $0.ports + $0.members })
        return interfaces.filter { other in
            guard other.name != interface.name, !held.contains(other.name) else { return false }
            return switch other.kind {
            case .card: true
            case .bond, .vlan: interface.kind == .bridge
            case .bridge, .other: false
            }
        }.map(\.name)
    }
}

nonisolated enum InterfaceName {
    /// What Linux and Proxmox take.
    static func check(_ name: String, besides taken: Set<String>) -> TypingCheck {
        if name.isEmpty { return .empty }
        if taken.contains(name) { return .wrong("Ce nom est déjà pris") }
        if name.count > 15 { return .wrong("Quinze caractères au plus") }
        if name.count == 1 { return .unfinished("Deux caractères au moins") }
        return name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]+([:.][0-9]+)?/) != nil ? .valid : .wrong("Lettres et chiffres, en commençant par une lettre")
    }
}

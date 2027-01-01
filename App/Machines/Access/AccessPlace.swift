import ProxmoxKit

/// Where something is granted, `/vms/110`, in the words of whoever looks at it.
nonisolated struct AccessPlace: Hashable, Sendable {
    let path: String

    init(_ path: String) { self.path = path }

    static let server = AccessPlace("/")
    static let machines = AccessPlace("/vms")
    static let storages = AccessPlace("/storage")
    static func machine(_ id: Machine.ID) -> AccessPlace { AccessPlace("/vms/\(id)") }

    private var steps: [String] { path.split(separator: "/").map(String.init) }

    /// Whether anything can be under it.
    var hasContents: Bool { !(steps.count > 1 && ["vms", "storage", "nodes"].contains(steps[0])) }

    /// What a role can be about there.
    var areas: Set<AccessArea> {
        switch steps.first {
        case "vms": [.machines]
        case "storage": [.storages]
        case "pool": [.machines, .storages, .pools]
        case "nodes": [.host]
        case "access": [.accounts]
        case "sdn": [.networks]
        case "mapping": [.devices]
        default: Set(AccessArea.allCases)
        }
    }

    /// « Toutes les machines », « Stockage local », `accueil-web`
    func title(among machines: [Machine]) -> String { machine(among: machines) ?? words(among: machines).name.sentence }

    /// « donné sur le stockage local »
    func origin(among machines: [Machine] = []) -> String {
        let words = words(among: machines)
        return "donné sur \(words.article)\(words.name)"
    }

    /// The name of the one it is about.
    private func machine(among machines: [Machine]) -> String? { steps.count == 2 && steps[0] == "vms" ? machines.first { String($0.id) == steps[1] }?.name : nil }

    private func words(among machines: [Machine]) -> (article: String, name: String) {
        let rest = steps.dropFirst().joined(separator: "/")
        return switch (steps.first, rest.isEmpty) {
        case (nil, _): ("", "tout le serveur")
        case ("vms", true): ("", "toutes les machines")
        case ("vms", false): ("", machine(among: machines) ?? "machine \(rest)")
        case ("storage", true): ("", "tous les stockages")
        case ("storage", false): ("le ", "stockage \(rest)")
        case ("pool", true): ("", "tous les pools")
        case ("pool", false): ("le ", "pool \(rest)")
        case ("nodes", true): ("", "tous les hôtes")
        case ("nodes", false): ("l’", "hôte \(rest)")
        case ("access", true): ("les ", "comptes et droits")
        case ("sdn", true): ("les ", "réseaux virtuels")
        case ("mapping", true): ("les ", "périphériques partagés")
        default: ("", path)
        }
    }
}

/// One of the things rights are about. Proxmox tells them apart by the beginning of their names.
nonisolated enum AccessArea: CaseIterable, Hashable, Sendable {
    case machines, storages, host, accounts, pools, networks, devices

    init?(of privilege: String) {
        switch privilege.prefix(while: { $0 != "." }) {
        case "VM": self = .machines
        case "Datastore": self = .storages
        case "Sys": self = .host
        case "User", "Group", "Realm": self = .accounts
        case "Pool": self = .pools
        case "SDN": self = .networks
        case "Mapping": self = .devices
        default: return nil
        }
    }

    /// « les machines »
    var words: String {
        switch self {
        case .machines: "les machines"
        case .storages: "les stockages"
        case .host: "le serveur"
        case .accounts: "les comptes"
        case .pools: "les pools"
        case .networks: "les réseaux virtuels"
        case .devices: "les périphériques"
        }
    }

    /// « Machines »
    var title: String { String(words.drop { $0 != " " }.dropFirst()).sentence }
}

nonisolated extension String {
    /// With a capital, and nothing else changed: `VM` stays `VM`.
    var sentence: String { prefix(1).uppercased() + dropFirst() }
}

import ProxmoxKit

/// The options of the whole server, in French.
nonisolated enum OptionWords {
    static let languages = [
        Choice("", "Celle du navigateur"), Choice("fr", "Français"), Choice("de", "Allemand"), Choice("en", "Anglais"), Choice("ar", "Arabe"), Choice("eu", "Basque"), Choice("ca", "Catalan"),
        Choice("zh_CN", "Chinois simplifié"), Choice("zh_TW", "Chinois traditionnel"), Choice("kr", "Coréen"), Choice("hr", "Croate"), Choice("da", "Danois"), Choice("es", "Espagnol"),
        Choice("ka", "Géorgien"), Choice("he", "Hébreu"), Choice("it", "Italien"), Choice("ja", "Japonais"), Choice("nl", "Néerlandais"), Choice("nb", "Norvégien bokmål"), Choice("nn", "Norvégien nynorsk"),
        Choice("fa", "Persan"), Choice("pl", "Polonais"), Choice("pt_BR", "Portugais du Brésil"), Choice("ru", "Russe"), Choice("sl", "Slovène"), Choice("sv", "Suédois"), Choice("tr", "Turc"), Choice("ukr", "Ukrainien"),
    ]

    static let consoles = [Choice("", "La plus adaptée"), Choice("html5", "noVNC"), Choice("xtermjs", "xterm.js"), Choice("vv", "SPICE")]
}

nonisolated extension ServerOptions.LimitedWork {
    var title: String {
        switch self {
        case .others: "Le reste"
        case .clone: "Clonage"
        case .move: "Déplacement de disque"
        case .restore: "Restauration"
        case .migration: "Migration"
        }
    }
}

nonisolated extension ServerOptions.ShutdownPolicy {
    var title: String {
        switch self {
        case .conditional: "Selon qu’il s’arrête ou redémarre"
        case .freeze: "L’attendent"
        case .failover: "Repartent ailleurs, après une minute"
        case .migrate: "Déménagent avant"
        }
    }
}

nonisolated extension ServerOptions.SecurityKeyPart {
    var title: String {
        switch self {
        case .name: "Clés de sécurité, nom"
        case .domain: "Leur domaine"
        case .address: "Leur adresse"
        }
    }

    var example: String {
        switch self {
        case .name: "Mon Proxmox"
        case .domain: "pve.example.org"
        case .address: "https://pve.example.org:8006"
        }
    }
}

nonisolated extension ServerOptions.TagShape {
    var title: String {
        switch self {
        case .circle: "Pastille"
        case .dense: "Trait"
        case .full: "Nom entier"
        case .none: "Cachées"
        }
    }
}

nonisolated extension ServerOptions.TagFreedom {
    var title: String {
        switch self {
        case .any: "Toutes"
        case .existing: "Celles qui existent"
        case .list: "Celles d’une liste"
        case .none: "Aucune"
        }
    }
}

nonisolated extension ServerOptions {
    /// `Restauration 100 Mo/s`
    var limits: [String] { LimitedWork.allCases.compactMap { work in self[limit: work].map { "\(work.title) \(Amount.text(Int64($0) * 1024))/s" } } }

    /// Those that new machines are offered: `De 200 à 299`.
    var numbers: String { lastNumber.map { "De \(firstNumber ?? 100) à \($0)" } ?? "À partir de \(firstNumber ?? 100)" }
}

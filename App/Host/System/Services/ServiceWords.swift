import ProxmoxKit
import SwiftUI

/// What a service does, and what is lost when it stops.
nonisolated struct ServiceWords {
    let title: String
    let symbol: String
    let loss: String

    /// In the order they are looked for.
    private static let known: [(id: HostService.ID, words: ServiceWords)] = [
        ("pveproxy", Self(title: "Interface web et API", symbol: "globe", loss: "Plus personne n’entrerait dans Proxmox, ni l’interface web ni Trame.")),
        ("pvedaemon", Self(title: "Exécution des actions", symbol: "bolt", loss: "Proxmox ne ferait plus rien de ce qu’on lui demande.")),
        ("pve-cluster", Self(title: "Configuration de Proxmox", symbol: "folder.badge.gearshape", loss: "Les réglages des machines ne seraient plus lisibles, et plus personne n’entrerait dans Proxmox.")),
        ("tailscaled", Self(title: "Tailscale", symbol: "network", loss: "Le serveur quitte Tailscale. Si Trame passe par là, elle le perd, et il faudra un écran et un clavier branchés dessus pour revenir.")),
        ("sshd", Self(title: "Accès SSH", symbol: "terminal", loss: "Plus personne n’entre en SSH, même pour réparer. Trame, elle, passe par l’interface web et continue.")),
        ("pvescheduler", Self(title: "Sauvegardes planifiées", symbol: "calendar.badge.clock", loss: "Les sauvegardes planifiées et les réplications ne partent plus.")),
        ("pvestatd", Self(title: "Mesures et états", symbol: "chart.xyaxis.line", loss: "Les courbes s’arrêtent, et l’état des machines n’est plus à jour.")),
        ("pve-firewall", Self(title: "Pare-feu", symbol: "shield", loss: "Les règles du serveur et des machines ne sont plus appliquées\u{00A0}: tout ce qu’elles ferment s’ouvre.")),
        ("proxmox-firewall", Self(title: "Pare-feu nftables", symbol: "shield.lefthalf.filled", loss: "Les règles des serveurs réglés sur nftables ne sont plus appliquées.")),
        ("pvefw-logger", Self(title: "Journal du pare-feu", symbol: "list.bullet.rectangle", loss: "Ce que le pare-feu bloque n’est plus noté.")),
        ("postfix", Self(title: "Envoi des courriels", symbol: "envelope", loss: "Les courriels du serveur ne partent plus, ceux des sauvegardes compris.")),
        ("pve-notify-worker", Self(title: "Envoi des notifications", symbol: "bell", loss: "Les notifications ne partent plus.")),
        ("chrony", Self(title: "Mise à l’heure", symbol: "clock", loss: "L’horloge dérive peu à peu. Les codes à usage unique finissent par être refusés.")),
        ("systemd-timesyncd", Self(title: "Mise à l’heure", symbol: "clock", loss: "L’horloge dérive peu à peu. Les codes à usage unique finissent par être refusés.")),
        ("cron", Self(title: "Commandes planifiées", symbol: "timer", loss: "Les commandes planifiées de Linux ne partent plus.")),
        ("ksmtuned", Self(title: "Mémoire partagée entre VM", symbol: "memorychip", loss: "Les VM ne partagent plus la mémoire qu’elles ont en commun\u{00A0}: elles en prennent davantage.")),
        ("lxcfs", Self(title: "Ressources vues des conteneurs", symbol: "shippingbox", loss: "Les conteneurs allumés peuvent planter\u{00A0}: ils y lisent leur mémoire et leurs processeurs.")),
        ("pve-lxc-syscalld", Self(title: "Appels système des conteneurs", symbol: "shippingbox", loss: "Quelques fonctions des conteneurs, comme créer des périphériques, sont refusées.")),
        ("qmeventd", Self(title: "Arrêts des VM", symbol: "desktopcomputer", loss: "Une VM qui s’éteint d’elle-même n’est plus rangée proprement.")),
        ("spiceproxy", Self(title: "Consoles SPICE", symbol: "display", loss: "Les consoles SPICE ne s’ouvrent plus. Celles de Trame, si.")),
        ("corosync", Self(title: "Liaison entre serveurs", symbol: "point.3.connected.trianglepath.dotted", loss: "Ce serveur quitte le groupe\u{00A0}: les réglages n’y changent plus, et ses machines peuvent être arrêtées.")),
        ("pve-ha-crm", Self(title: "Haute disponibilité, le groupe", symbol: "heart", loss: "Personne ne décide plus où relancer les machines d’un serveur en panne.")),
        ("pve-ha-lrm", Self(title: "Haute disponibilité, ce serveur", symbol: "heart", loss: "Les machines en haute disponibilité quittent ce serveur, ou ne sont plus surveillées.")),
        ("systemd-journald", Self(title: "Journal du système", symbol: "text.alignleft", loss: "Plus rien n’est noté\u{00A0}: une panne ne laisserait aucune trace.")),
        ("syslog", Self(title: "Journal en fichiers", symbol: "doc.text", loss: "Le journal n’est plus copié dans /var/log.")),
    ]

    fileprivate static func words(for id: HostService.ID) -> (rank: Int, words: ServiceWords?) {
        known.firstIndex { $0.id == id }.map { ($0, known[$0].words) } ?? (known.count, nil)
    }
}

nonisolated extension HostService {
    var words: ServiceWords { ServiceWords.words(for: id).words ?? ServiceWords(title: id, symbol: "gearshape", loss: summary) }

    /// It ties servers together: alone, one has no use for it, and it does not start.
    func isNeedless(among count: Int) -> Bool { id == "corosync" && count < 2 && state == .stopped }

    /// Off, when it should have started with the server.
    var isMissing: Bool { state == .stopped && startsWithHost == true }

    var status: (text: String, color: Color?) {
        switch state {
        case .running: ("En marche", Theme.good)
        case .finished: ("Fait", Theme.good)
        case .stopped: ("À l’arrêt", isMissing ? Theme.warning : nil)
        case .failed: ("En panne", Theme.danger)
        case .changing: ("Change d’état", Theme.warning)
        }
    }
}

nonisolated extension [HostService] {
    /// What is broken first, then what should run, then what does, then the rest.
    /// - Parameter count: how many servers there are.
    func byConcern(among count: Int) -> [HostService] {
        func concern(_ service: HostService) -> Int { service.state == .failed ? 0 : service.isMissing && !service.isNeedless(among: count) ? 1 : service.state == .stopped ? 3 : 2 }
        return sorted { (concern($0), ServiceWords.words(for: $0.id).rank, $0.id) < (concern($1), ServiceWords.words(for: $1.id).rank, $1.id) }
    }
}

/// The pages about the server itself, in the order of the sidebar.
nonisolated enum HostSection: String, CaseIterable, Hashable, Sendable {
    case console, network, disks, backups, firewall, accounts, notifications, updates, system

    var title: String { identity.title }
    var symbol: String { identity.symbol }
    /// What people call it otherwise.
    var otherNames: [String] { identity.otherNames }
    /// For the search: what is set there, in the words of Proxmox and of who looks for it.
    var keywords: String { identity.keywords }

    private var identity: (title: String, symbol: String, otherNames: [String], keywords: String) {
        switch self {
        case .console: ("Console", "terminal", ["shell", "terminal du serveur"], "ssh root hôte node xterm ligne de commande")
        case .network: ("Réseau", "network", ["network", "interfaces"], "vmbr0 bridge pont bond agrégat vlan ip adresse passerelle gateway mtu")
        case .disks: ("Disques", "internaldrive", ["disks", "disques physiques"], "smart santé zfs lvm thin directory partition gpt effacer wipe ssd usure")
        case .backups: ("Sauvegardes", "calendar.badge.clock", ["sauvegardes planifiées", "backup"], "vzdump planning horaire rétention jobs automatique")
        case .firewall: ("Pare-feu", "shield", ["firewall"], "datacenter règles groupes de sécurité alias ipset journal")
        case .accounts: ("Comptes", "person.2", ["utilisateurs", "permissions"], "users groups roles rôles jetons token api acl realms domaines tfa totp mot de passe pool")
        case .notifications: ("Notifications", "bell", ["alertes"], "mail smtp gotify webhook ntfy discord slack telegram téléphone sendmail matcher cible influxdb graphite métriques")
        case .updates: ("Mises à jour", "arrow.down.circle", ["updates", "apt"], "paquets upgrade dépôts repositories no-subscription version")
        case .system: ("Système", "gearshape", ["réglages du serveur"], "dns hosts heure fuseau services certificat acme journal syslog abonnement")
        }
    }
}

import ProxmoxKit

/// What the owner of a homelab calls the things they look for most, when it is not what is written on the page.
///
/// The rest is found by its title, its name in Proxmox and its keywords.
enum EverydayWords {
    static func names(of entry: OptionEntry) -> [String] { settings[entry.id] ?? [] }

    private static let disks = ["disque dur", "disques", "agrandir un disque", "ajouter un disque", "déplacer un disque", "taille du disque", "espace", "espace disque"]
    private static let graphics = ["GPU", "carte graphique"]

    private static let settings: [OptionEntry.ID: [String]] = [
        Setting.memory.id: ["RAM", "mémoire vive"],
        Setting<Int?>.cores.id: ["CPU", "processeur", "vCPU"],
        Setting.processorLimit.id: ["limiter le processeur", "limiter le CPU"],
        Setting.volume(of: "scsi0").id: disks,
        Setting.volume(of: "rootfs").id: disks + ["partager un dossier", "monter un dossier"],
        Setting.media(of: "ide2").id: ["ISO", "image ISO", "monter un ISO"],
        Setting.bridge(of: "net0").id: ["réseau", "adresse", "IP", "adresse IP", "IP fixe", "MAC", "adresse MAC", "VLAN", "pont", "débit", "vitesse", "ajouter une carte réseau"],
        Setting.address(of: "net0", in: .virtualMachine).id: ["adresse", "IP", "adresse IP", "IP fixe"],
        Setting.usbDevice(of: "usb0").id: ["clé USB"],
        Setting.pciDevice(of: "hostpci0").id: graphics,
        Setting.devicePath(of: "dev0").id: graphics + ["clé USB"],
        Setting.sharedFolder(of: "virtiofs0").id: ["partager un dossier"],
        Setting.display.id: ["écran", "console", "VNC"],
        Setting.firmware.id: ["BIOS", "UEFI"],
        Setting.startsAtBoot.id: ["démarrage", "démarrage automatique", "lancer avec le serveur"],
        Setting.bootDevices.id: ["disque de démarrage"],
        Setting.isProtected.id: ["protéger", "protection"],
        Setting.name(of: .virtualMachine).id: ["renommer", "changer le nom"],
        Setting.name(of: .container).id: ["nom", "renommer", "changer le nom"],
        Setting<String>.system.id: ["système", "OS"],
        Setting.nameserver.id: ["DNS"],
        Setting.usesLocalTime.id: ["heure", "fuseau horaire"],
        Setting.timezone.id: ["heure"],
        Setting.cloudInitKeys.id: ["SSH"],
        Setting.allowsNesting.id: ["Docker"],
        Setting.notes.id: ["description", "commentaire"],
        Setting.tags.id: ["tags", "labels"],
    ]
}

extension MachineTab {
    var otherNames: [String] {
        switch self {
        case .summary: ["graphiques", "consommation"]
        case .console: ["terminal", "écran", "VNC", "shell", "ligne de commande", "prendre la main", "contrôle à distance"]
        case .hardware, .options: []
        case .snapshots: ["snapshots", "revenir en arrière", "restaurer un instantané", "supprimer un instantané"]
        case .backups: ["backups", "restaurer", "restaurer une sauvegarde", "supprimer une sauvegarde"]
        case .firewall: ["firewall", "port", "ouvrir un port", "bloquer un port", "fermer un port", "ajouter une règle"]
        case .access: ["donner accès", "droits", "permissions", "utilisateurs"]
        case .tasks: ["journal", "logs", "historique", "erreurs"]
        }
    }

    var keywords: String {
        switch self {
        case .summary: "summary état utilisation statistiques"
        case .console: "noVNC xterm SPICE bureau clavier souris connexion"
        case .hardware: "hardware"
        case .options: "réglages paramètres"
        case .snapshots: "rollback point retour"
        case .backups: "vzdump archive retour"
        case .firewall: "règles ports filtrer autoriser interdire ssh http https"
        case .access: "accès compte rôle acl"
        case .tasks: "tasks échecs"
        }
    }
}

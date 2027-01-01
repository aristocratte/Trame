/// What a privilege of Proxmox allows, in the words of the person who will do it.
nonisolated struct PrivilegeWords {
    /// `VM.PowerMgmt`
    let name: String
    let words: String
    let level: Level

    /// From the least to the most. The most of what somebody can do somewhere is what he does there.
    enum Level: Int, Comparable {
        case nothing, see
        /// Worth saying by itself.
        case special
        case copy, use, configure, administer, everything

        static func < (left: Level, right: Level) -> Bool { left.rawValue < right.rawValue }
    }

    /// `Permissions.Modify`: whoever has it can give himself all the others.
    static let sharing = "Permissions.Modify"
    static let settings = ["CPU", "Memory", "Disk", "Network", "HWType", "Options"].map { "VM.Config.\($0)" }

    init(_ name: String, _ words: String, _ level: Level = .special) { (self.name, self.words, self.level) = (name, words, level) }

    /// What matters most first.
    static let all = [
        Self("VM.Backup", "sauvegarder et restaurer"), Self("VM.Snapshot", "prendre des instantanés"), Self("VM.Snapshot.Rollback", "revenir à un instantané"),
        Self("VM.PowerMgmt", "démarrer et arrêter", .use), Self("VM.Console", "ouvrir la console", .use), Self("VM.Clone", "cloner", .copy),
        Self("VM.Migrate", "migrer"), Self("VM.Replicate", "répliquer"),
        // Whoever can delete a machine can do the rest.
        Self("VM.Allocate", "créer et supprimer", .administer),
        Self(sharing, "donner des accès"),
        Self("VM.Config.CDROM", "changer le CD"), Self("VM.Config.Cloudinit", "régler cloud-init"),
        Self("VM.Config.CPU", "régler le processeur", .configure), Self("VM.Config.Memory", "régler la mémoire", .configure), Self("VM.Config.Disk", "régler les disques", .configure),
        Self("VM.Config.Network", "régler le réseau", .configure), Self("VM.Config.HWType", "changer le matériel émulé", .configure), Self("VM.Config.Options", "régler les options", .configure),
        Self("VM.Monitor", "utiliser le moniteur de QEMU"), Self("VM.GuestAgent.Audit", "interroger l’agent invité", .see), Self("VM.GuestAgent.FileRead", "lire des fichiers par l’agent"),
        Self("VM.GuestAgent.FileWrite", "écrire des fichiers par l’agent"), Self("VM.GuestAgent.FileSystemMgmt", "figer les disques par l’agent"),
        Self("VM.GuestAgent.Unrestricted", "lancer des commandes par l’agent"), Self("VM.Audit", "voir son état et ses réglages", .see),
        Self("Datastore.AllocateSpace", "y mettre des disques et des sauvegardes", .use), Self("Datastore.AllocateTemplate", "y mettre des images et des modèles", .use),
        Self("Datastore.Allocate", "le régler et supprimer ce qu’il contient", .administer), Self("Datastore.Audit", "voir ce qu’il contient", .see),
        Self("Sys.PowerMgmt", "l’éteindre et le redémarrer", .administer), Self("Sys.Modify", "changer ses réglages", .administer), Self("Sys.Console", "ouvrir sa console", .use),
        Self("Sys.Syslog", "lire ses journaux", .use), Self("Sys.AccessNetwork", "télécharger depuis Internet"), Self("Sys.Incoming", "recevoir des machines d’ailleurs"),
        Self("Sys.Audit", "voir son état", .see),
        Self("User.Modify", "gérer les comptes", .administer), Self("Group.Allocate", "gérer les groupes", .administer), Self("Realm.AllocateUser", "en ajouter dans un domaine", .administer),
        Self("Realm.Allocate", "gérer les domaines", .administer),
        Self("Pool.Allocate", "gérer les pools", .administer), Self("Pool.Audit", "voir ce qu’ils contiennent", .see),
        Self("SDN.Use", "y brancher des machines", .use), Self("SDN.Allocate", "gérer les réseaux", .administer), Self("SDN.Audit", "voir comment ils sont faits", .see),
        Self("Mapping.Use", "les brancher sur une machine", .use), Self("Mapping.Modify", "gérer les périphériques", .administer), Self("Mapping.Audit", "voir lesquels il y a", .see),
    ]

    private static let byName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    /// A server newer than this app may know others.
    static func of(_ privilege: String) -> PrivilegeWords { byName[privilege] ?? Self(privilege, privilege) }
}

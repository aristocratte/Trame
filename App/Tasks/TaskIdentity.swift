import Foundation
import ProxmoxKit

/// What a task is about, to find it among others.
nonisolated enum TaskFamily: String, CaseIterable, Identifiable {
    case power, backups, snapshots, machines, files, consoles, host

    var id: Self { self }

    var title: String {
        switch self {
        case .power: "Marche et arrêt"
        case .backups: "Sauvegardes"
        case .snapshots: "Instantanés"
        case .machines: "Machines"
        case .files: "Disques et fichiers"
        case .consoles: "Consoles"
        case .host: "Serveur"
        }
    }
}

/// How a kind of task is called and drawn.
private nonisolated struct TaskIdentity {
    let title: String
    let symbol: String
    let family: TaskFamily

    init(_ title: String, _ symbol: String, _ family: TaskFamily) {
        (self.title, self.symbol, self.family) = (title, symbol, family)
    }
}

nonisolated extension TaskRecord {
    var title: String { Self.identities[kind]?.title ?? kind }
    var symbol: String { Self.identities[kind]?.symbol ?? "gearshape" }
    var family: TaskFamily { Self.identities[kind]?.family ?? .host }

    var isRunning: Bool { state == .running }

    /// `4 s`. `nil` while it runs.
    var duration: String? {
        guard case .ended(let end, _) = state else { return nil }
        return Duration.seconds(max(0, end.timeIntervalSince(startedAt))).coarse
    }

    var failure: String? {
        guard case .ended(_, let outcome) = state else { return nil }
        // A console is always left before its end.
        return family == .consoles && outcome == .cutShort ? nil : outcome.failure
    }

    /// The machine it is about: `109`, or the one in `109@local` for one of its files.
    var machine: Machine.ID? {
        subject.flatMap { $0.prefixMatch(of: /([0-9]+)(@|-|$)/) }.flatMap { Machine.ID($0.1) }
    }

    /// Containers say `vz` where virtual machines say `qm`.
    private static let identities: [String: TaskIdentity] = {
        let ofMachines = [
            "start": TaskIdentity("Démarrage", "play", .power),
            "stop": TaskIdentity("Arrêt forcé", "stop", .power),
            "shutdown": TaskIdentity("Extinction", "power", .power),
            "reboot": TaskIdentity("Redémarrage", "arrow.clockwise", .power),
            "reset": TaskIdentity("Réinitialisation", "arrow.counterclockwise", .power),
            "suspend": TaskIdentity("Mise en pause", "pause", .power),
            "pause": TaskIdentity("Mise en pause", "pause", .power),
            "resume": TaskIdentity("Reprise", "playpause", .power),
            "create": TaskIdentity("Création", "plus", .machines),
            "destroy": TaskIdentity("Suppression", "trash", .machines),
            "clone": TaskIdentity("Clonage", "square.on.square", .machines),
            "template": TaskIdentity("Conversion en modèle", "doc.on.doc", .machines),
            "migrate": TaskIdentity("Migration", "arrow.left.arrow.right", .machines),
            "config": TaskIdentity("Configuration", "slider.horizontal.3", .machines),
            "restore": TaskIdentity("Restauration", "arrow.up.bin", .backups),
            "snapshot": TaskIdentity("Instantané", "camera", .snapshots),
            "rollback": TaskIdentity("Restauration d’un instantané", "arrow.uturn.backward", .snapshots),
            "delsnapshot": TaskIdentity("Suppression d’un instantané", "trash", .snapshots),
            "move": TaskIdentity("Déplacement d’un disque", "internaldrive", .files),
            "mount": TaskIdentity("Montage des disques", "internaldrive", .files),
            "umount": TaskIdentity("Démontage des disques", "internaldrive", .files),
        ]
        var identities = [
            "qmigrate": TaskIdentity("Migration", "arrow.left.arrow.right", .machines),
            "startall": TaskIdentity("Démarrage des machines", "play", .power),
            "stopall": TaskIdentity("Extinction des machines", "power", .power),
            "suspendall": TaskIdentity("Mise en veille des machines", "moon", .power),
            "migrateall": TaskIdentity("Migration des machines", "arrow.left.arrow.right", .machines),
            "vzdump": TaskIdentity("Sauvegarde", "archivebox", .backups),
            "pbs-download": TaskIdentity("Extraction depuis une sauvegarde", "arrow.up.bin", .backups),

            "resize": TaskIdentity("Agrandissement d’un disque", "arrow.up.left.and.arrow.down.right", .files),
            "move_volume": TaskIdentity("Déplacement d’un disque", "internaldrive", .files),
            "imgdel": TaskIdentity("Suppression d’un fichier", "trash", .files),
            "unknownimgdel": TaskIdentity("Suppression d’un disque orphelin", "trash", .files),
            "imgcopy": TaskIdentity("Envoi d’un fichier", "square.and.arrow.up", .files),
            "download": TaskIdentity("Téléchargement", "arrow.down.circle", .files),
            "push_file": TaskIdentity("Envoi d’un fichier", "square.and.arrow.up", .files),
            "pull_file": TaskIdentity("Récupération d’un fichier", "square.and.arrow.down", .files),

            "vncproxy": TaskIdentity("Console", "terminal", .consoles),
            "termproxy": TaskIdentity("Console", "terminal", .consoles),
            "spiceproxy": TaskIdentity("Console", "terminal", .consoles),
            "vncshell": TaskIdentity("Console du serveur", "terminal", .consoles),
            "spiceshell": TaskIdentity("Console du serveur", "terminal", .consoles),

            "aptupdate": TaskIdentity("Recherche de mises à jour", "arrow.triangle.2.circlepath", .host),
            "srvstart": TaskIdentity("Démarrage d’un service", "gearshape", .host),
            "srvstop": TaskIdentity("Arrêt d’un service", "gearshape", .host),
            "srvrestart": TaskIdentity("Redémarrage d’un service", "gearshape", .host),
            "srvreload": TaskIdentity("Rechargement d’un service", "gearshape", .host),
            "reloadnetworkall": TaskIdentity("Rechargement du réseau", "network", .host),
            "hastart": TaskIdentity("Démarrage par la haute disponibilité", "play", .power),
            "hastop": TaskIdentity("Arrêt par la haute disponibilité", "stop", .power),
            "hashutdown": TaskIdentity("Extinction par la haute disponibilité", "power", .power),
            "hamigrate": TaskIdentity("Migration par la haute disponibilité", "arrow.left.arrow.right", .machines),
            "clustercreate": TaskIdentity("Création du cluster", "server.rack", .host),
            "clusterjoin": TaskIdentity("Entrée dans un cluster", "server.rack", .host),
            "auth-realm-sync": TaskIdentity("Synchronisation des comptes", "person.2", .host),
            "auth-realm-sync-test": TaskIdentity("Essai de synchronisation des comptes", "person.2", .host),

            "acmeregister": TaskIdentity("Inscription ACME", "checkmark.seal", .host),
            "acmeupdate": TaskIdentity("Modification du compte ACME", "checkmark.seal", .host),
            "acmerefresh": TaskIdentity("Actualisation du compte ACME", "checkmark.seal", .host),
            "acmedeactivate": TaskIdentity("Désactivation du compte ACME", "checkmark.seal", .host),
            "acmenewcert": TaskIdentity("Commande d’un certificat", "checkmark.seal", .host),
            "acmerenew": TaskIdentity("Renouvellement du certificat", "checkmark.seal", .host),
            "acmerevoke": TaskIdentity("Révocation du certificat", "checkmark.seal", .host),

            "diskinit": TaskIdentity("Initialisation d’un disque", "internaldrive", .host),
            "wipedisk": TaskIdentity("Effacement d’un disque", "internaldrive", .host),
            "dircreate": TaskIdentity("Création d’un dossier de stockage", "externaldrive", .host),
            "dirremove": TaskIdentity("Suppression d’un dossier de stockage", "externaldrive", .host),
            "lvmcreate": TaskIdentity("Création d’un stockage LVM", "externaldrive", .host),
            "lvmremove": TaskIdentity("Suppression d’un stockage LVM", "externaldrive", .host),
            "lvmthincreate": TaskIdentity("Création d’un stockage LVM-Thin", "externaldrive", .host),
            "lvmthinremove": TaskIdentity("Suppression d’un stockage LVM-Thin", "externaldrive", .host),
            "zfscreate": TaskIdentity("Création d’un stockage ZFS", "externaldrive", .host),
            "zfsremove": TaskIdentity("Suppression d’un stockage ZFS", "externaldrive", .host),
            "cephsetpool": TaskIdentity("Modification d’un pool Ceph", "externaldrive", .host),
            "cephsetflags": TaskIdentity("Réglages de Ceph", "externaldrive", .host),
            "cephfscreate": TaskIdentity("Création de CephFS", "externaldrive", .host),
            "cephdestroyfs": TaskIdentity("Suppression de CephFS", "externaldrive", .host),
        ]
        for (part, name) in ["mds": "d’un MDS", "mgr": "d’un gestionnaire", "mon": "d’un moniteur", "osd": "d’un OSD", "pool": "d’un pool"] {
            identities["cephcreate\(part)"] = TaskIdentity("Création \(name) Ceph", "externaldrive", .host)
            identities["cephdestroy\(part)"] = TaskIdentity("Suppression \(name) Ceph", "externaldrive", .host)
        }
        for (kind, identity) in ofMachines {
            identities["vz\(kind)"] = identity
            identities["qm\(kind)"] = identity
        }
        // For a virtual machine, this one writes the memory to a disk. Freezing it is `qmpause`.
        identities["qmsuspend"] = TaskIdentity("Mise en veille prolongée", "moon", .power)
        return identities
    }()
}

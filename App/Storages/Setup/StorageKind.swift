/// The kinds of storages Proxmox knows, and what it takes to set one up.
nonisolated enum StorageKind: String, CaseIterable, Sendable {
    case dir, nfs, cifs, pbs, zfspool, lvmthin, lvm, btrfs, iscsi, cephfs, rbd

    /// One thing to say about a storage.
    struct Question: Hashable, Sendable, Identifiable {
        /// As Proxmox calls it.
        let name: String
        let title: String
        var prompt = ""
        var isNeeded = true
        /// The server can be asked what there is.
        var isFound = false
        /// Rarely touched.
        var isFine = false

        var id: String { name }
    }

    var title: String {
        switch self {
        case .dir: "Dossier"
        case .nfs: "NFS"
        case .cifs: "Partage Windows"
        case .pbs: "Backup Server"
        case .zfspool: "ZFS"
        case .lvmthin: "LVM-thin"
        case .lvm: "LVM"
        case .btrfs: "BTRFS"
        case .iscsi: "iSCSI"
        case .cephfs: "CephFS"
        case .rbd: "Ceph RBD"
        }
    }

    var symbol: String {
        switch self {
        case .dir, .btrfs: "folder"
        case .nfs, .cifs: "externaldrive.connected.to.line.below"
        case .pbs: "archivebox"
        case .zfspool: "checkmark.shield"
        case .lvmthin, .lvm: "square.stack.3d.up"
        case .iscsi: "network"
        case .cephfs, .rbd: "circle.hexagongrid"
        }
    }

    var help: String {
        switch self {
        case .dir: "Un dossier du serveur, ou un disque monté"
        case .nfs: "Un partage d’un NAS ou d’un autre Linux"
        case .cifs: "SMB\u{00A0}: un partage de Windows, d’un NAS ou d’un Mac"
        case .pbs: "Proxmox Backup Server\u{00A0}: des sauvegardes qui ne gardent que ce qui change"
        case .zfspool: "Un pool qui existe déjà sur le serveur"
        case .lvmthin: "Des disques qui ne prennent que ce qui est écrit"
        case .lvm: "Un groupe de volumes qui existe déjà"
        case .btrfs: "Un dossier sur un système de fichiers BTRFS"
        case .iscsi: "Un disque offert par un autre serveur"
        case .cephfs, .rbd: "Un cluster Ceph"
        }
    }

    var questions: [Question] {
        let host = Question(name: "server", title: "Serveur", prompt: "192.168.1.10")
        return switch self {
        case .dir: [Question(name: "path", title: "Chemin", prompt: "/mnt/usb"), Question(name: "is_mountpoint", title: "Dossier où un disque est monté", prompt: "yes", isNeeded: false, isFine: true)]
        case .btrfs: [Question(name: "path", title: "Chemin", prompt: "/mnt/btrfs")]
        case .nfs: [host, Question(name: "export", title: "Partage", prompt: "/volume1/proxmox", isFound: true), Question(name: "options", title: "Options de montage", prompt: "vers=4.2", isNeeded: false, isFine: true)]
        case .cifs: [
            host, Question(name: "username", title: "Compte", prompt: "aris", isNeeded: false), Question(name: "share", title: "Partage", prompt: "proxmox", isFound: true),
            Question(name: "domain", title: "Domaine", isNeeded: false, isFine: true), Question(name: "subdir", title: "Sous-dossier", prompt: "/pve", isNeeded: false, isFine: true),
            Question(name: "smbversion", title: "Version de SMB", prompt: "3.11", isNeeded: false, isFine: true),
        ]
        case .pbs: [
            host, Question(name: "username", title: "Compte", prompt: "sauvegarde@pbs"), Question(name: "fingerprint", title: "Empreinte du certificat", prompt: "AA:BB:…", isNeeded: false),
            Question(name: "datastore", title: "Datastore", prompt: "main", isFound: true), Question(name: "namespace", title: "Espace de noms", isNeeded: false, isFine: true),
            Question(name: "port", title: "Port", prompt: "8007", isNeeded: false, isFine: true),
        ]
        case .zfspool: [Question(name: "pool", title: "Pool", prompt: "tank", isFound: true), Question(name: "blocksize", title: "Taille des blocs", prompt: "16k", isNeeded: false, isFine: true)]
        case .lvm: [Question(name: "vgname", title: "Groupe de volumes", prompt: "vg0", isFound: true)]
        case .lvmthin: [Question(name: "vgname", title: "Groupe de volumes", prompt: "pve"), Question(name: "thinpool", title: "Pool", prompt: "data", isFound: true)]
        case .iscsi: [Question(name: "portal", title: "Portail", prompt: "192.168.1.10"), Question(name: "target", title: "Cible", prompt: "iqn.2005-10.org.freenas:pve", isFound: true)]
        case .cephfs: [Question(name: "monhost", title: "Moniteurs", prompt: "10.0.0.1 10.0.0.2", isNeeded: false), Question(name: "username", title: "Compte", prompt: "admin", isNeeded: false)]
        case .rbd: [Question(name: "pool", title: "Pool", prompt: "rbd"), Question(name: "monhost", title: "Moniteurs", prompt: "10.0.0.1 10.0.0.2", isNeeded: false), Question(name: "username", title: "Compte", prompt: "admin", isNeeded: false)]
        }
    }

    var hasPassword: Bool { self == .cifs || self == .pbs }

    /// What it can hold, the usual choice first.
    var contents: [Choice<String>] {
        let disks = [Choice("images", "Disques de VM"), Choice("rootdir", "Conteneurs")]
        return switch self {
        case .dir, .nfs, .cifs, .btrfs: [Choice("backup", "Sauvegardes"), Choice("iso", "Installeurs"), Choice("vztmpl", "Modèles"), Choice("snippets", "Scripts"), Choice("import", "Imports")] + disks
        case .cephfs: [Choice("backup", "Sauvegardes"), Choice("iso", "Installeurs"), Choice("vztmpl", "Modèles"), Choice("snippets", "Scripts")]
        case .zfspool, .lvm, .lvmthin, .rbd: disks
        case .pbs: [Choice("backup", "Sauvegardes")]
        case .iscsi: [Choice("images", "Disques de VM")]
        }
    }

    var usualContents: Set<String> {
        switch self {
        case .dir, .nfs, .cifs, .btrfs, .cephfs: ["backup", "iso", "vztmpl"]
        case .iscsi: []
        default: Set(contents.map(\.value))
        }
    }

    /// What it takes to ask the server what there is, by the names it goes by in the question.
    func query(from options: [String: String], password: String) -> [String: String]? {
        switch self {
        case .nfs, .iscsi:
            let name = self == .nfs ? "server" : "portal"
            return options[name].flatMap { $0.isEmpty ? nil : [name: $0] }
        case .cifs, .pbs:
            guard let server = options["server"], !server.isEmpty else { return nil }
            if self == .pbs, password.isEmpty { return nil }
            return ["server": server, "username": options["username"] ?? "", "password": password, "fingerprint": options["fingerprint"] ?? "", "domain": options["domain"] ?? ""].filter { !$0.value.isEmpty }
        case .lvmthin: return options["vgname"].flatMap { $0.isEmpty ? nil : ["vg": $0] }
        case .lvm, .zfspool: return [:]
        case .dir, .btrfs, .cephfs, .rbd: return nil
        }
    }
}

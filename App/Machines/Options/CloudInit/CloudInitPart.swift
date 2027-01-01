import ProxmoxKit

/// What cloud-init tells the machine comes in four parts. Each can be a file of the host instead of what Proxmox writes.
nonisolated enum CloudInitPart: String, CaseIterable, Sendable {
    case user, network, meta, vendor

    var title: String {
        switch self {
        case .user: "Fichier user"
        case .network: "Fichier network"
        case .meta: "Fichier meta"
        case .vendor: "Fichier vendor"
        }
    }

    /// What such a file does to the settings on the page. Follows where it is.
    var effect: String {
        switch self {
        case .user: "remplace l’utilisateur, le mot de passe, les clés SSH et la mise à jour"
        case .network: "remplace les adresses et les DNS"
        case .meta: "remplace l’identité que Proxmox donne à la machine"
        case .vendor: "complète ce que Proxmox écrit"
        }
    }
}

extension MachineFile {
    /// `local:snippets/user.yaml`. Empty when Proxmox writes this part itself.
    subscript(part: CloudInitPart) -> String {
        get { Fields(self[.cloudInitFiles])[part.rawValue] ?? "" }
        set {
            var fields = Fields(self[.cloudInitFiles])
            fields[part.rawValue] = newValue.isEmpty ? nil : newValue
            self[.cloudInitFiles] = fields.text
        }
    }
}

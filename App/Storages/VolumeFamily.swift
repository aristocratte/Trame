import ProxmoxKit

/// What a storage can hold, as people sort it. The disks of both kinds of machines read as one family.
nonisolated enum VolumeFamily: Hashable, Sendable {
    case backups, disks, installers, templates, scripts
    case other(String)

    init(_ kind: Volume.Kind) {
        self = switch kind {
        case .backup: .backups
        case .virtualMachineDisk, .containerDisk: .disks
        case .installer: .installers
        case .containerTemplate: .templates
        case .snippet: .scripts
        case .other(let name): .other(name)
        }
    }

    /// Those a storage takes, and those it holds although it does not take them any more.
    static func all(of storage: Storage, holding volumes: [Volume]) -> [VolumeFamily] {
        let found = Set(storage.accepts.map(VolumeFamily.init)).union(volumes.map { VolumeFamily($0.kind) })
        return found.sorted { ($0.rank, $0.title) < ($1.rank, $1.title) }
    }

    private var rank: Int {
        switch self {
        case .disks: 0
        case .backups: 1
        case .installers: 2
        case .templates: 3
        case .scripts: 4
        case .other: 5
        }
    }

    var title: String {
        switch self {
        case .backups: "Sauvegardes"
        case .disks: "Disques"
        case .installers: "Installeurs"
        case .templates: "Modèles"
        case .scripts: "Scripts"
        case .other("import"): "Imports"
        case .other(let name): name
        }
    }

    var symbol: String {
        switch self {
        case .backups: "archivebox"
        case .disks: "internaldrive"
        case .installers: "opticaldisc"
        case .templates: "shippingbox"
        case .scripts: "scroll"
        case .other: "doc"
        }
    }
}

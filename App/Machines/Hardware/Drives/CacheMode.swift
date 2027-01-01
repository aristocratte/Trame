/// How the server's memory stands between a virtual machine and its disk.
nonisolated enum CacheMode: String, CaseIterable, Identifiable, Sendable {
    case none, directsync, writethrough, writeback, unsafe

    var id: Self { self }

    var title: String {
        switch self {
        case .none: "Sans cache"
        case .directsync: "Synchrone"
        case .writethrough: "En lecture"
        case .writeback: "En écriture"
        case .unsafe: "Sans garantie"
        }
    }

    var explanation: String {
        switch self {
        case .none: "Le serveur ne garde rien en mémoire. Seul le cache du disque lui-même sert."
        case .directsync: "Rien en mémoire, et chaque écriture attend d’être sur le disque."
        case .writethrough: "La mémoire du serveur accélère les lectures. Chaque écriture attend d’être sur le disque."
        case .writeback: "La mémoire du serveur accélère les lectures et les écritures. Une coupure de courant perd les dernières."
        case .unsafe: "Comme «\u{00A0}En écriture\u{00A0}», sans jamais attendre le disque, même quand la machine le demande."
        }
    }

    /// How much of what goes by is kept in the memory of the server, for a picture.
    var inMemory: Double {
        switch self {
        case .none, .directsync: 0
        case .writethrough: 0.5
        case .writeback, .unsafe: 1
        }
    }

    /// How much of what has been written is on the disk already, for a picture.
    var onDisk: Double {
        switch self {
        case .directsync, .writethrough: 1
        case .none: 0.8
        case .writeback: 0.5
        case .unsafe: 0.15
        }
    }
}

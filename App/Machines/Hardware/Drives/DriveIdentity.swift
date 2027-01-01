import ProxmoxKit

/// What is in a drive for discs.
nonisolated enum DiscContent: Hashable {
    case empty
    /// The drive of the server itself.
    case serverDrive
    case cloudInit
    /// `debian-12.8.0-amd64-netinst.iso`
    case image(String)

    init(_ disk: Disk) {
        self = switch disk.volume {
        case _ where disk.isCloudInit: .cloudInit
        case "none": .empty
        case "cdrom": .serverDrive
        default: .image(disk.volume.fileName)
        }
    }
}

/// A disk or a drive in the words of whoever uses the machine.
nonisolated struct DriveIdentity: Hashable {
    let title: String
    let symbol: String
    /// Its slot, what is in it, and what is set in an unusual way.
    let facts: [String]

    init(_ disk: Disk, in configuration: Configuration) {
        let isFolder = disk.volume.hasPrefix("/")
        var content = DiskRequest(volume: disk.volume).map { "À créer sur \($0.storage)" } ?? disk.volume
        switch disk.use {
        case .data where disk.id == "rootfs":
            (title, symbol) = ("Disque système", "internaldrive")
        case .data:
            (title, symbol) = (disk.id == configuration.startDisk ? "Disque de démarrage" : "Disque de données", "internaldrive")
        case .folder(let path):
            (title, symbol) = (path, isFolder ? "folder" : "internaldrive")
        case .firmware:
            (title, symbol) = ("Disque UEFI", "switch.2")
        case .trustedModule:
            (title, symbol) = ("Module TPM \(configuration[.trustedModuleVersion].dropFirst())", "lock.shield")
        case .unused:
            (title, symbol) = ("Disque débranché", "externaldrive")
        case .media:
            switch DiscContent(disk) {
            case .cloudInit: (title, symbol) = ("Disque cloud-init", "cloud")
            case .empty: (title, symbol, content) = ("Lecteur CD/DVD", "opticaldisc", "Vide")
            case .serverDrive: (title, symbol, content) = ("Lecteur CD/DVD", "opticaldisc", "Lecteur du serveur")
            case .image(let name): (title, symbol, content) = ("Lecteur CD/DVD", "opticaldisc", name)
            }
        }
        let image = configuration[.importedImage(of: disk.id)]
        if !image.isEmpty { content += ", copie de \(image.fileName)" }
        facts = [disk.id, content] + [disk.unusualOptions(in: configuration).joined(separator: ", ")].filter { !$0.isEmpty }
    }
}

extension Configuration {
    /// The disk a virtual machine starts from.
    nonisolated var startDisk: Disk.ID? {
        let disks = disks.filter { $0.use == .data }.map(\.id)
        let order = self[.bootDevices]
        return order.isEmpty ? disks.first : order.first(where: disks.contains)
    }
}

extension Disk {
    /// How much it holds. `nil` when nobody knows, or when it does not matter.
    nonisolated var shownSize: Int64? {
        switch use {
        // Whatever is asked for, Proxmox makes them of 4 MiB.
        case .firmware, .trustedModule: isPlanned ? 4 << 20 : size
        // An empty drive may still have the size of its last disc written down.
        case .media where storage == nil: nil
        // Copied from an image, it takes the size of the image.
        default: size == 0 ? nil : size
        }
    }

    /// What is not as Proxmox usually has it, in a few words each. What matters most comes first: the end is cut when there is no room.
    nonisolated func unusualOptions(in configuration: Configuration) -> [String] {
        let slot = id
        var found: [String] = []
        func note(_ words: String, when isUnusual: Bool) { if isUnusual { found.append(words) } }

        switch use {
        case .firmware: return configuration[.hasSecureBootKeys] ? ["Clés Secure Boot"] : []
        case .media, .trustedModule, .unused: return []
        case .data, .folder: break
        }
        // Proxmox leaves the volumes of a container out unless told otherwise: worth saying, whoever chose it. A folder of the server never goes in.
        note("Hors sauvegardes", when: !configuration[.isBackedUp(slot)] && storage != nil)
        note("Lecture seule", when: configuration[.isReadOnly(slot)])
        note("Oublié à l’arrêt", when: configuration[.forgetsWrites(slot)])

        if DiskBus(slot: slot) != nil {
            let cache = CacheMode(rawValue: configuration[.cache(of: slot)]) ?? .none
            note("Cache \(cache.rawValue)", when: cache != .none)
            note("TRIM", when: configuration[.discards(slot)])
            note("SSD", when: configuration[.looksLikeSSD(slot)])
            note("Thread dédié", when: configuration[.hasOwnThread(slot)])
            note("Débit limité", when: DiskLimit.allCases.contains { configuration[.limit($0, of: slot)] != nil })
            note("E/S \(configuration[.asynchronousIO(of: slot)])", when: !configuration[.asynchronousIO(of: slot)].isEmpty)
            note("N° \(configuration[.serialNumber(of: slot)])", when: !configuration[.serialNumber(of: slot)].isEmpty)
        } else {
            note(configuration[.mountOptions(of: slot)].joined(separator: ", "), when: !configuration[.mountOptions(of: slot)].isEmpty)
            note("Quotas", when: configuration[.hasQuotas(slot)])
            if let hasAccessLists = configuration[.hasAccessLists(slot)] { note(hasAccessLists ? "ACL" : "Sans ACL", when: true) }
        }
        note("Non répliqué", when: !configuration[.isReplicated(slot)])
        note("Partagé", when: configuration[.isShared(slot)])
        return found
    }
}

extension String {
    /// `debian.iso` in `local:iso/debian.iso`.
    nonisolated var fileName: String {
        String(split(separator: ":", maxSplits: 1).last?.split(separator: "/").last ?? "")
    }
}

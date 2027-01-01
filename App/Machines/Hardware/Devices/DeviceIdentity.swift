import ProxmoxKit

/// A device in the words of whoever uses the machine.
nonisolated struct DeviceIdentity: Hashable {
    let title: String
    /// Its slot, which one it is, and how it is set.
    let facts: [String]

    init(_ device: Device, in configuration: Configuration, on server: HostOffer?) {
        let slot = device.id
        var (title, facts) = (device.kind.title, [String]())
        func note(_ words: String, when isWorthSaying: Bool = true) { if isWorthSaying, !words.isEmpty { facts.append(words) } }

        switch device.kind {
        case .usb, .pci:
            let source = DeviceSource(of: PartDraft(slot: slot, text: configuration[slot]))
            switch source.mode {
            case .server:
                title = Self.name(of: source.identifier, on: server) ?? title
                note(source.identifier)
            case .mapping:
                title = source.mapping
                note("Correspondance du cluster")
            case .spice:
                title = "USB par SPICE"
                note("Branché sur l’ordinateur qui affiche l’écran")
            }
            if device.kind == .usb {
                note("USB 3", when: configuration[.isUSB3(slot)])
            } else {
                note("Toutes ses fonctions", when: source.mode == .server && PCIAddress.hasAllFunctions(source.identifier))
                note("PCI Express", when: configuration[.isPCIExpress(slot)])
                note("Écran principal", when: configuration[.isMainGraphics(slot)])
                note("Sans ROM", when: !configuration[.exposesFirmware(slot)])
                note(configuration[.mediatedDevice(of: slot)])
            }
        case .serialPort:
            let port = configuration[.serialPort(of: slot)]
            note(port == "socket" ? "Console du serveur" : port)
            note("Sert d’écran", when: configuration[.display] == slot)
        case .parallelPort:
            note(configuration[slot] ?? "")
        case .soundCard:
            note(SoundCard.title(configuration[.soundCard]))
            note(configuration[.soundOutput] == "none" ? "Sans sortie" : "Sortie SPICE")
        case .randomSource:
            note(configuration[.randomSource])
            if let bytes = configuration[.randomBytes] {
                note(bytes == 0 ? "Sans limite" : "\(Amount.text(Int64(bytes))) toutes les \(Amount.number(Double(configuration[.randomPeriod] ?? 1000)))\u{00A0}ms")
            }
        case .watchdog:
            note(configuration[.watchdogModel])
            note(WatchdogAction.title(configuration[.watchdogAction]))
        case .sharedFolder:
            title = configuration[.sharedFolder(of: slot)]
            note("Dossier du serveur")
            let cache = configuration[.sharedFolderCache(of: slot)]
            note("Cache \(cache)", when: cache != "auto")
            note("Accès direct", when: configuration[.bypassesCache(slot)])
            note("ACL", when: configuration[.exposesAccessLists(slot)])
            note("Attributs étendus", when: configuration[.exposesAttributes(slot)] && !configuration[.exposesAccessLists(slot)])
        case .node:
            title = configuration[.devicePath(of: slot)]
            if let user = configuration[.deviceUser(of: slot)] { note("uid \(user)") }
            if let group = configuration[.deviceGroup(of: slot)] { note("gid \(group)") }
            note(configuration[.deviceMode(of: slot)])
            note("Lecture seule", when: configuration[.deniesWriting(slot)])
        }
        self.title = title
        self.facts = [slot] + facts
    }

    /// A card given with all its functions goes by the name of the first.
    private static func name(of identifier: String, on server: HostOffer?) -> String? {
        guard let server else { return nil }
        return (server.usbDevices + server.pciDevices).first { $0.id == identifier || $0.id == "\(identifier).0" }?.name
    }
}

nonisolated enum SoundCard {
    static let choices = [Choice("ich9-intel-hda", "Intel HDA (ICH9)"), Choice("intel-hda", "Intel HDA (ICH6)"), Choice("AC97", "AC’97")]

    static func title(_ model: String) -> String { choices.first { $0.value == model }?.title ?? model }
}

/// What happens to a machine that has stopped answering.
nonisolated enum WatchdogAction {
    static let choices = [
        Choice("reset", "Redémarrer"), Choice("shutdown", "Éteindre proprement"), Choice("poweroff", "Couper le courant"), Choice("pause", "Mettre en pause"),
        Choice("debug", "Le noter seulement"), Choice("none", "Ne rien faire"),
    ]

    /// Without one, the machine starts again.
    static func title(_ action: String) -> String { choices.first { $0.value == (action.isEmpty ? "reset" : action) }?.title ?? action }
}

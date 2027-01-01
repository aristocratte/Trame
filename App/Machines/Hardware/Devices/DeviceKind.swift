import ProxmoxKit

/// What a machine can be given besides its disks and its network cards.
nonisolated enum DeviceKind: Hashable, CaseIterable, Sendable {
    case usb, pci, serialPort, parallelPort, soundCard, randomSource, watchdog, sharedFolder
    /// A file of `/dev` on the server, for a container.
    case node

    static func offered(to kind: Machine.Kind) -> [DeviceKind] {
        kind == .container ? [.node] : allCases.filter { $0 != .node }
    }

    var title: String {
        switch self {
        case .usb: "Périphérique USB"
        case .pci: "Périphérique PCI"
        case .serialPort: "Port série"
        case .parallelPort: "Port parallèle"
        case .soundCard: "Carte son"
        case .randomSource: "Générateur aléatoire"
        case .watchdog: "Chien de garde"
        case .sharedFolder: "Dossier partagé"
        case .node: "Périphérique du serveur"
        }
    }

    var symbol: String {
        switch self {
        case .usb: "cable.connector.horizontal"
        case .pci: "puzzlepiece.extension"
        case .serialPort: "terminal"
        case .parallelPort: "printer"
        case .soundCard: "speaker.wave.2"
        case .randomSource: "dice"
        case .watchdog: "timer"
        case .sharedFolder: "folder"
        case .node: "cable.connector.horizontal"
        }
    }

    /// Those a machine uses, in order.
    func slots(in configuration: Configuration) -> [String] {
        // The only one without a number.
        self == .watchdog ? ["watchdog"].filter { configuration[$0] != nil } : configuration.slots(of: family)
    }

    /// The first one nothing uses, `nil` when they are all taken.
    func freeSlot(in configuration: Configuration) -> String? {
        self == .watchdog ? ["watchdog"].first { configuration[$0] == nil } : configuration.freeSlot(of: family, below: count(in: configuration))
    }

    /// `usb` in `usb0`.
    private var family: String {
        switch self {
        case .usb: "usb"
        case .pci: "hostpci"
        case .serialPort: "serial"
        case .parallelPort: "parallel"
        case .soundCard: "audio"
        case .randomSource: "rng"
        case .watchdog: "watchdog"
        case .sharedFolder: "virtiofs"
        case .node: "dev"
        }
    }

    private func count(in configuration: Configuration) -> Int {
        switch self {
        // Systems of the last fifteen years all find them behind one controller.
        case .usb: ["l26", "win8", "win10", "win11"].contains(configuration[.system]) ? 15 : 5
        case .pci: 16
        case .serialPort: 4
        case .parallelPort: 3
        case .soundCard, .randomSource, .watchdog: 1
        case .sharedFolder: 10
        case .node: 256
        }
    }
}

/// One of them, in the slot it has.
nonisolated struct Device: Hashable, Identifiable {
    let kind: DeviceKind
    /// `usb0`
    let id: String
}

extension Configuration {
    nonisolated func devices(in kind: Machine.Kind) -> [Device] {
        DeviceKind.offered(to: kind).flatMap { family in family.slots(in: self).map { Device(kind: family, id: $0) } }
    }
}

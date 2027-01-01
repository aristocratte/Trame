import ProxmoxKit

/// The consoles of a machine: those it has, and what the others would need.
nonisolated struct ConsoleOffer: Hashable {
    struct Way: Hashable {
        let kind: ConsoleKind
        /// What stands before it. `nil` when it can be opened.
        let gap: Gap?
    }

    enum Gap: Hashable {
        /// The machine runs without it, and will have it at its next start.
        case atNextStart
        /// Chosen here, and not applied yet.
        case onceApplied
        case missing(Lack)
    }

    enum Lack: Hashable {
        /// Proxmox only opens a port that ends on the server: `serial0: socket`.
        case serialPort
        /// All it shows is text, on its serial port: `vga: serial0`.
        case displayOffSerialPort
        /// Nothing draws its picture: `vga: none`.
        case display
        /// Its picture comes out of a graphics card of the host, plugged into this slot.
        case displayOffCard(slot: String)
    }

    /// What can be opened comes first. There is always one, open or not.
    let ways: [Way]
    /// Its screen wants to know how far the mouse goes, not where it is: the pointer of the Mac has to stay in it.
    let hasRelativePointer: Bool

    init(_ kind: Machine.Kind, _ inventory: Inventory) {
        switch kind {
        case .container:
            ways = [Way(kind: .terminal, gap: nil)]
        case .virtualMachine:
            let screen = Way(kind: .screen, gap: Self.gap(in: inventory, for: \.lackOfScreen))
            let terminal = Way(kind: .terminal, gap: Self.gap(in: inventory, for: \.lackOfTerminal))
            ways = screen.gap != nil && terminal.gap == nil ? [terminal, screen] : [screen, terminal]
        }
        hasRelativePointer = kind == .virtualMachine && inventory.running.hasRelativePointer
    }

    private init(ways: [Way], hasRelativePointer: Bool) { (self.ways, self.hasRelativePointer) = (ways, hasRelativePointer) }

    /// Without those that are not there, unless nothing is.
    var onlyOpen: ConsoleOffer {
        let open = ways.filter { $0.gap == nil }
        return open.isEmpty ? self : ConsoleOffer(ways: open, hasRelativePointer: hasRelativePointer)
    }

    /// A container has the same one whatever is set: nobody waits for its settings to be read.
    static func reading<Setup>(of machine: Machine, from setup: Reading<Setup>, _ inventory: (Setup) -> Inventory) -> Reading<ConsoleOffer> {
        if machine.kind == .container {
            let nothing = Configuration()
            return .ready(ConsoleOffer(.container, Inventory(running: nothing, stored: nothing, wanted: nothing)))
        }
        return switch setup {
        case .pending: .pending
        case .failed(let reason): .failed(reason)
        case .ready(let setup): .ready(ConsoleOffer(.virtualMachine, inventory(setup)))
        }
    }

    /// The one that was chosen, or else the first.
    func way(_ choice: ConsoleKind?) -> Way { ways.first { $0.kind == choice } ?? ways[0] }

    private static func gap(in inventory: Inventory, for lack: (Configuration) -> Lack?) -> Gap? {
        guard let missing = lack(inventory.running) else { return nil }
        if lack(inventory.stored) == nil { return .atNextStart }
        return lack(inventory.wanted) == nil ? .onceApplied : .missing(missing)
    }
}

private nonisolated extension Configuration {
    /// The serial port that serves as a display: `serial0`.
    var displayPort: String? {
        if case .serial(let port) = VirtualDisplay(self[.display]) { "serial\(port)" } else { nil }
    }

    var lackOfScreen: ConsoleOffer.Lack? {
        // Proxmox then leaves the virtual display out, whatever is written about it.
        if let slot = slots(of: "hostpci").first(where: { self[.isMainGraphics($0)] }) { return .displayOffCard(slot: slot) }
        // Proxmox would open the serial port again to show it, and whoever comes second finds that mute.
        if displayPort != nil { return .displayOffSerialPort }
        return VirtualDisplay(self[.display]) == .absent ? .display : nil
    }

    /// Without the tablet Proxmox gives to all but those that have SPICE.
    var hasRelativePointer: Bool { !self[.hasTablet] || VirtualDisplay(self[.display])?.hasSpice == true }

    var lackOfTerminal: ConsoleOffer.Lack? {
        // The port that serves as a display, or else the first one that ends on the server.
        let ports = displayPort.map { [$0] } ?? slots(of: "serial")
        return ports.contains { self[.serialPort(of: $0)] == "socket" } ? nil : .serialPort
    }
}

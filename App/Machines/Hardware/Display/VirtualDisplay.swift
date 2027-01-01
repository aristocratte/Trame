/// What draws the screen of a virtual machine.
nonisolated enum VirtualDisplay: Hashable, Sendable {
    case standard, virtio, virgl, vmware, cirrus
    /// Several of them at once for Windows. Linux adds the others by itself.
    case spice(screens: Int)
    /// Text only, on one of the machine's serial ports.
    case serial(port: Int)
    case absent

    /// `std`, `qxl2`, `serial0`. `nil` for one that a later version of Proxmox adds.
    init?(_ text: String) {
        switch text {
        case "std": self = .standard
        case "virtio": self = .virtio
        case "virtio-gl": self = .virgl
        case "vmware": self = .vmware
        case "cirrus": self = .cirrus
        case "none": self = .absent
        default:
            if let match = text.wholeMatch(of: /qxl([234]?)/) {
                self = .spice(screens: Int(match.1) ?? 1)
            } else if let match = text.wholeMatch(of: /serial([0-3])/), let port = Int(match.1) {
                self = .serial(port: port)
            } else {
                return nil
            }
        }
    }

    var text: String {
        switch self {
        case .standard: "std"
        case .virtio: "virtio"
        case .virgl: "virtio-gl"
        case .vmware: "vmware"
        case .cirrus: "cirrus"
        case .spice(let screens): screens > 1 ? "qxl\(screens)" : "qxl"
        case .serial(let port): "serial\(port)"
        case .absent: "none"
        }
    }

    /// What Proxmox gives it when nobody says how much, in MiB. `nil` when it draws nothing.
    var usualMemory: Int? {
        switch self {
        case .standard, .vmware, .spice: 16
        case .virtio, .virgl: 256
        case .cirrus: 4
        case .serial, .absent: nil
        }
    }

    var hasSpice: Bool { isSameCard(as: .spice(screens: 1)) }

    /// Whatever its number of screens, or its port.
    func isSameCard(as other: VirtualDisplay) -> Bool {
        switch (self, other) {
        case (.spice, .spice), (.serial, .serial): true
        default: self == other
        }
    }
}

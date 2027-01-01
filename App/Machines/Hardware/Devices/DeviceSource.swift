import ProxmoxKit

/// Which device of the server a machine is given, and how it is told apart.
nonisolated struct DeviceSource: Hashable, Sendable {
    enum Mode: Hashable, Sendable {
        /// One of this server, by what it is or where it is plugged in.
        case server
        /// A name given to it for the whole cluster.
        case mapping
        /// Whatever is plugged into the computer that shows the screen. USB only.
        case spice
    }

    var mode = Mode.server
    /// `046d:c52b`, `1-1.2`, `0000:01:00.0`. Kept while another mode is tried, like the name.
    var identifier = ""
    var mapping = ""

    init(of device: PartDraft) {
        (identifier, mapping) = (device[Self.host(of: device.slot)], device[.deviceMapping(of: device.slot)])
        if !mapping.isEmpty { mode = .mapping }
        if identifier.lowercased() == "spice" { (mode, identifier) = (.spice, "") }
    }

    func write(in device: inout PartDraft) {
        device[Self.host(of: device.slot)] = switch mode {
        case .server: identifier
        case .mapping: ""
        case .spice: "spice"
        }
        device[.deviceMapping(of: device.slot)] = mode == .mapping ? mapping : ""
    }

    private static func host(of slot: String) -> Setting<String> {
        slot.hasPrefix("usb") ? .usbDevice(of: slot) : .pciDevice(of: slot)
    }
}

extension TypingCheck {
    /// `046d:c52b` for a device wherever it is plugged in, `1-1.2` for whatever is in a port.
    nonisolated static func usbIdentifier(_ text: String) -> TypingCheck {
        let example = "Un identifiant comme 046d:c52b, ou un port comme 1-1.2"
        if text.isEmpty { return .empty }
        if text.wholeMatch(of: /(0x)?[0-9A-Fa-f]{4}:(0x)?[0-9A-Fa-f]{4}|[0-9]+-[0-9]+(\.[0-9]+)*/) != nil { return .valid }
        return text.wholeMatch(of: /[0-9A-Fa-fx]{1,6}(:[0-9A-Fa-fx]{0,6})?|[0-9]+(-[0-9.]*)?/) != nil ? .unfinished(example) : .wrong(example)
    }

    /// `0000:01:00.0`, or `0000:01:00` for all the functions of a card. Several are separated by `;`.
    nonisolated static func pciIdentifier(_ text: String) -> TypingCheck {
        let example = "Une adresse comme 0000:01:00.0"
        if text.isEmpty { return .empty }
        if text.wholeMatch(of: /([0-9A-Fa-f]{4}:)?[0-9A-Fa-f]{2}:[0-9A-Fa-f]{2}(\.[0-7])?(;([0-9A-Fa-f]{4}:)?[0-9A-Fa-f]{2}:[0-9A-Fa-f]{2}(\.[0-7])?)*/) != nil { return .valid }
        return text.allSatisfy { $0.isASCIIHexDigit || ":.;".contains($0) } ? .unfinished(example) : .wrong(example)
    }

    /// The name of something shared by a whole cluster.
    nonisolated static func mappingName(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        guard text.wholeMatch(of: /[A-Za-z][A-Za-z0-9_-]*/) != nil else { return .wrong("Une lettre, puis des lettres, des chiffres, - et _") }
        return text.count > 1 ? .valid : .unfinished("Deux caractères au moins")
    }
}

/// Which part of a PCI card a machine is given.
nonisolated enum PCIAddress {
    /// `0000:01:00` in `0000:01:00.0`
    static func withoutFunction(_ address: String) -> String {
        String(address.prefix { $0 != "." })
    }

    static func hasAllFunctions(_ address: String) -> Bool {
        !address.isEmpty && !address.contains(".")
    }
}

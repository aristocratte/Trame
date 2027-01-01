import ProxmoxKit
import SwiftUI

/// Which device a machine is given: one the server has, one typed, or a name known by the whole cluster.
struct DeviceSourceField: View {
    let kind: DeviceKind
    let devices: [HostOffer.HostDevice]
    @Binding var source: DeviceSource

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Segments(choices: modes, selection: $source.mode)
            switch source.mode {
            case .server:
                if !devices.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(devices) { device in
                            ChoiceLine(title: device.name, detail: device.id, isSelected: isChosen(device)) { source.identifier = device.id }
                        }
                    }
                }
                Field(title: kind == .usb ? "Identifiant ou port" : "Adresse") {
                    CheckedEntry(title: "Identifiant", text: $source.identifier, prompt: kind == .usb ? "046d:c52b" : "0000:01:00.0", check: check)
                }
            case .mapping:
                Field(title: "Nom") {
                    CheckedEntry(title: "Nom", text: $source.mapping, prompt: "Nom de la correspondance", check: check)
                        .help("Mapping\u{00A0}: le nom donné au périphérique dans Centre de données, Correspondances.")
                }
            case .spice: EmptyView()
            }
        }
    }

    private var modes: [Choice<DeviceSource.Mode>] {
        [Choice(.server, "Sur le serveur"), Choice(.mapping, "Correspondance")] + (kind == .usb ? [Choice(.spice, "Par SPICE")] : [])
    }

    private func isChosen(_ device: HostOffer.HostDevice) -> Bool {
        device.id == source.identifier || kind == .pci && PCIAddress.hasAllFunctions(source.identifier) && PCIAddress.withoutFunction(device.id) == source.identifier
    }

    private var check: TypingCheck { Self.check(source, for: kind) }

    static func check(_ source: DeviceSource, for kind: DeviceKind) -> TypingCheck {
        switch source.mode {
        case .server: kind == .usb ? .usbIdentifier(source.identifier) : .pciIdentifier(source.identifier)
        case .mapping: .mappingName(source.mapping)
        case .spice: .valid
        }
    }
}

import ProxmoxKit
import SwiftUI

/// What a container is, and what Proxmox writes inside it.
struct ContainerSystemBlock: View, OptionHolder {
    let machine: Machine
    let file: MachineFile

    private static let name = OptionEntry(.name(of: .container), "Nom d’hôte", "character.cursor.ibeam", keywords: "hostname nom renommer rename")
    private static let system = OptionEntry(.system, "Distribution", "shippingbox", keywords: "ostype os type système debian ubuntu alpine")
    private static let timezone = OptionEntry(.timezone, "Fuseau horaire", "globe", keywords: "timezone heure horloge")
    private static let architecture = OptionEntry(.architecture, "Architecture", "cpu", keywords: "arch amd64 arm64")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .container ? [name, system] + NameServiceRows.entries + [timezone, architecture] : []
    }

    var body: some View {
        Block(title: "Système") {
            OptionGrid {
                GuardedRow(Self.name, .name(of: .container), in: file, prompt: "CT\(machine.id)", rule: .hostName)
                PickerRow(Self.system, selection: file.binding(.system), choices: GuestSystem.container)
                    .help("Dit à Proxmox comment écrire le réseau et le nom dans le conteneur. Ne change pas ce qui est installé.")
                NameServiceRows(file: file)
                OptionRow(Self.timezone) { TimezoneField(zone: file.binding(.timezone)).frame(width: 172) }
                OptionRow(Self.architecture) { Text(file[.architecture]).font(.text).foregroundStyle(Theme.secondary) }
                    .help("Choisie pour de bon à la création.")
            }
        }
    }
}

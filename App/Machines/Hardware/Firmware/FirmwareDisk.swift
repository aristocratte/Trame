import ProxmoxKit
import SwiftUI

/// Where UEFI keeps its settings. Without it, the machine forgets them each time it stops.
struct FirmwareDisk: View {
    /// The names of those that take disks.
    let storages: [String]
    let file: MachineFile
    @State private var storage: String?

    private static let slot = "efidisk0"
    private static let disk = OptionEntry(.volume(of: slot), "Disque UEFI", "internaldrive", keywords: "efidisk0 efi vars ovmf")
    private static let keys = OptionEntry(.hasSecureBootKeys, "Clés Secure Boot", "key", keywords: "secure boot pre-enrolled-keys microsoft")

    static let entries = [disk, keys]

    var body: some View {
        if let disk = file.configuration.disk(Self.slot) {
            OptionRow(Self.disk) {
                Text(disk.storage ?? disk.volume).font(.text).foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle)
                if disk.isPlanned {
                    IconButton(symbol: "minus", title: "Ne pas ajouter ce disque") { withAnimation(Motion.layout) { file[Self.slot] = nil } }
                }
            }
            if disk.isPlanned {
                SwitchRow(Self.keys, isOn: file.binding(.hasSecureBootKeys)).help("Celles de Microsoft et des distributions, choisies à la création du disque.")
            } else {
                OptionRow(Self.keys) {
                    Text(file[.hasSecureBootKeys] ? "Installées" : "Absentes").font(.text).foregroundStyle(Theme.secondary)
                }
                .help("Choisies à la création du disque.")
            }
        } else if let leaving = file.leaving(where: { $0.id == Self.slot }) {
            OptionRow(Self.disk) {
                Button("Garder") { withAnimation(Motion.layout) { file.keep(leaving) } }.buttonStyle(.secondary)
            }
            .help("Il est encore là jusqu’au prochain démarrage, avec ses réglages.")
        } else if let first = storages.first {
            let choice = Binding { storage ?? first } set: { storage = $0 }
            OptionRow(Self.disk) {
                PickerField(title: "Stockage du disque UEFI", selection: choice, choices: storages.map { Choice($0, $0) }).frame(width: 124)
                Button("Ajouter") {
                    withAnimation(Motion.layout) { file[Self.slot] = "\(choice.wrappedValue):1,efitype=4m,pre-enrolled-keys=1" }
                }
                .buttonStyle(.secondary)
            }
            .help("Sans lui, la machine oublie ses réglages UEFI à chaque arrêt.")
        } else {
            OptionRow(Self.disk) { Text("Aucun stockage ne prend de disque").font(.text).foregroundStyle(Theme.secondary) }
        }
    }
}

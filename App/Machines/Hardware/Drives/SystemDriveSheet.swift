import ProxmoxKit
import SwiftUI

/// The small volumes Proxmox keeps for a virtual machine besides its disks. There is one of each at most.
struct SystemDriveSheet: View {
    enum Drive: Hashable, CaseIterable {
        case firmware, trustedModule, cloudInit

        var title: String {
            switch self {
            case .firmware: "Disque UEFI"
            case .trustedModule: "Module TPM"
            case .cloudInit: "Disque cloud-init"
            }
        }

        var symbol: String {
            switch self {
            case .firmware: "switch.2"
            case .trustedModule: "lock.shield"
            case .cloudInit: "cloud"
            }
        }
    }

    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile
    let drive: Drive

    private let slots: DriveSlots
    @State private var storage: String
    @State private var draft: PartDraft

    init(snapshot: ClusterSnapshot, machine: Machine, file: MachineFile, drive: Drive) {
        (self.snapshot, self.machine, self.file, self.drive) = (snapshot, machine, file, drive)
        slots = DriveSlots(taken: file.inventory.everything)
        let storages = snapshot.diskStorages(for: machine)
        let usual = file.configuration.disks.lazy.compactMap(\.storage).first { name in storages.contains { $0.name == name } }
        _storage = State(initialValue: usual ?? storages.first?.name ?? "")
        let draft = switch drive {
        case .firmware: PartDraft(slot: "efidisk0", text: "efitype=4m,pre-enrolled-keys=1")
        case .trustedModule: PartDraft(slot: "tpmstate0", text: "version=v2.0")
        case .cloudInit: PartDraft(slot: slots.forDisc ?? "ide2", text: "media=cdrom")
        }
        _draft = State(initialValue: draft)
    }

    var body: some View {
        SheetFrame(title: drive.title, symbol: drive.symbol, confirmation: "Ajouter", isReady: storages.contains { $0.name == storage }) {
            // Its size is always the same: the figure only says that it has to be made.
            draft[.volume(of: draft.slot)] = drive == .cloudInit ? "\(storage):cloudinit" : DiskRequest(storage: storage, size: 1).volume
            file.plug(draft)
        } content: {
            Field(title: "Stockage") { StorageCards(storages: storages, selection: $storage) }
            switch drive {
            case .firmware:
                SwitchRow(OptionEntry(.hasSecureBootKeys, "Clés Secure Boot de Microsoft", "key"), isOn: $draft.setting { _ in .hasSecureBootKeys })
                    .help("Pre-enrolled keys\u{00A0}: Secure Boot est actif dès le premier démarrage, avec les clés de Microsoft et des distributions.")
                AdvancedFold {
                    Field(title: "Taille des variables") {
                        Segments(choices: [Choice("4m", "4\u{00A0}Mo"), Choice("2m", "2\u{00A0}Mo")], selection: $draft.setting { _ in .firmwareDiskSize })
                            .help("Secure Boot demande 4\u{00A0}Mo.")
                    }
                }
            case .trustedModule:
                Field(title: "Version") {
                    Segments(choices: [Choice("v2.0", "TPM 2.0"), Choice("v1.2", "TPM 1.2")], selection: $draft.setting { _ in .trustedModuleVersion })
                        .help("Elle ne pourra plus changer. Windows 11 demande la 2.0.")
                }
            case .cloudInit:
                Field(title: "Emplacement") {
                    SlotField(slots: slots, slot: Binding { draft.slot } set: { draft.plug(into: $0) }, buses: DriveSlots.busesForDiscs)
                }
            }
        }
        .environment(nil as MachineFile?)
    }

    private var storages: [Storage] { snapshot.diskStorages(for: machine) }
}

import ProxmoxKit
import SwiftUI

/// What the machine finds before its system: firmware, chipset, disk controller.
struct FirmwareBlock: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    private static let firmware = OptionEntry(.firmware, "Micrologiciel", "memorychip", keywords: "bios uefi ovmf seabios efi firmware carte mère")
    private static let chipset = OptionEntry(.chipset, "Chipset", "cpu", keywords: "machine q35 i440fx pcie version carte mère motherboard")
    private static let version = OptionEntry(.chipset, "Version", "number")
    private static let iommu = OptionEntry(.virtualIOMMU, "vIOMMU", "point.3.connected.trianglepath.dotted", keywords: "iommu virtuelle vfio passthrough intel virtio")
    private static let controller = OptionEntry(.diskController, "Contrôleur SCSI", "cable.connector", keywords: "scsihw disques lsi virtio single megaraid pvscsi controller")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .virtualMachine ? [firmware, chipset, iommu, controller] + FirmwareDisk.entries : []
    }

    private static let controllers = [
        Choice("virtio-scsi-single", "VirtIO SCSI single"), Choice("virtio-scsi-pci", "VirtIO SCSI"), Choice("lsi", "LSI 53C895A"), Choice("lsi53c810", "LSI 53C810"),
        Choice("megasas", "MegaRAID SAS"), Choice("pvscsi", "VMware PVSCSI"),
    ]

    var body: some View {
        Block(title: "Carte mère") {
            Halves {
                VStack(alignment: .leading, spacing: 10) {
                    OptionCards(Self.firmware) {
                        firmwareCard("SeaBIOS", "seabios", use: "Le BIOS classique : marche partout, sans disque à part.")
                        firmwareCard("UEFI", "ovmf", use: "Demandé par Windows 11, Secure Boot et les cartes graphiques passées à la machine.")
                    }
                    .standsIn(for: file[.firmware] == "ovmf" ? [] : FirmwareDisk.entries)
                    VStack(spacing: 2) {
                        if file[.firmware] == "ovmf" { FirmwareDisk(storages: session.snapshot?.diskStorages(for: machine).map(\.name) ?? [], file: file) }
                        PickerRow(Self.controller, selection: file.binding(.diskController), choices: Self.controllers)
                            .help("« Single » donne à chaque disque son propre contrôleur, et son propre fil d’exécution s’il le demande.")
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    OptionCards(Self.chipset) {
                        chipsetCard(.i440fx, use: "L’ancien, avec des emplacements PCI.")
                        chipsetCard(.q35, use: "Le récent, avec des emplacements PCI Express.")
                    }
                    VStack(spacing: 2) {
                        if let chipset { PickerRow(Self.version, selection: version(of: chipset), choices: versions(of: chipset)) }
                        OptionRow(Self.iommu) { Segments(choices: units, selection: file.binding(.virtualIOMMU)) }
                            .help("IOMMU virtuelle : laisse la machine confier à son tour ses cartes à d’autres machines.")
                    }
                }
            }
        }
    }

    private func firmwareCard(_ title: String, _ value: String, use: String) -> some View {
        let isChosen = file[.firmware] == value
        return ChoiceCard(title: title, isSelected: isChosen) {
            withAnimation(Motion.layout) { file[.firmware] = value }
        } picture: {
            FirmwarePicture(isUEFI: value == "ovmf", isChosen: isChosen)
        }
        .help(use)
    }

    private var chipset: Chipset? { Chipset(file[.chipset]) }

    private func chipsetCard(_ family: Chipset.Family, use: String) -> some View {
        let isChosen = chipset?.family == family
        return ChoiceCard(title: family.rawValue, isSelected: isChosen) {
            guard !isChosen else { return }
            withAnimation(Motion.layout) { choose(family) }
        } picture: {
            ChipsetPicture(family: family, isChosen: isChosen)
        }
        .help(use)
    }

    private func choose(_ family: Chipset.Family) {
        if Chipset(file.kept[.chipset])?.family == family {
            // In the version it had.
            file["machine"] = file.kept["machine"]
        } else {
            file[.chipset] = Chipset(family).text
            // Intel's only exists on q35.
            if family != .q35, file[.virtualIOMMU] == "intel" { file[.virtualIOMMU] = "" }
        }
    }

    private func version(of chipset: Chipset) -> Binding<String> {
        Binding { chipset.version ?? "" } set: { file[.chipset] = Chipset(chipset.family, version: $0.isEmpty ? nil : $0).text }
    }

    private func versions(of chipset: Chipset) -> [Choice<String>] {
        [Choice("", "La plus récente")] + Chipset.versions(of: chipset.family, in: session.offers[machine.node]?.chipsets ?? []).map { Choice($0, $0) }
    }

    private var units: [Choice<String>] {
        [Choice("", "Aucune")] + (chipset?.family == .q35 ? [Choice("intel", "Intel")] : []) + [Choice("virtio", "VirtIO")]
    }
}

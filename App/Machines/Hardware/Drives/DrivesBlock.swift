import ProxmoxKit
import SwiftUI

/// The disks and drives of a machine, and everything that can be done with them.
struct DrivesBlock: View, OptionHolder {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    @State private var sheet: DriveSheet?

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .container ? [.volumes] : [.disks, .discs, .cloudInitDrive, .trustedModule]
    }

    var body: some View {
        let disks = file.inventory.disks
        Block(title: "Disques", detail: disks.isEmpty ? "Aucun" : String(disks.count)) {
            if !disks.isEmpty {
                VStack(spacing: 2) {
                    ForEach(disks) { disk in
                        DriveRow(machine: machine, file: file, disk: disk, situation: situation(of: disk)) { sheet = $0 }
                            .found(by: entry(of: disk).map { [$0] } ?? [])
                    }
                }
            }
        } actions: {
            AddMenu { machine.kind == .container ? AnyView(containerParts) : AnyView(virtualMachineParts) }
                .invites(to: Self.entries(for: machine.kind).filter { !disks.compactMap(entry).contains($0) })
        }
        .sheet(item: $sheet) { DriveSheetView(session: session, snapshot: snapshot, machine: machine, file: file, sheet: $0) }
    }

    @ViewBuilder private var containerParts: some View {
        CommandItem(title: "Volume…", symbol: "internaldrive") { sheet = .newVolume }
        CommandItem(title: "Dossier du serveur…", symbol: "folder") { sheet = .newFolder }
    }

    @ViewBuilder private var virtualMachineParts: some View {
        let taken = file.inventory.everything
        CommandItem(title: "Disque…", symbol: "internaldrive") { sheet = .newDisk }
        CommandItem(title: "Lecteur CD/DVD…", symbol: "opticaldisc") { sheet = .newDisc }
        ForEach(SystemDriveSheet.Drive.allCases, id: \.self) { drive in
            CommandItem(title: "\(drive.title)…", symbol: drive.symbol, obstacle: drive.obstacle(in: taken)) { sheet = .newSystemDrive(drive) }
        }
    }

    /// That of UEFI is found among the settings of the motherboard.
    private func entry(of disk: Disk) -> OptionEntry? {
        if machine.kind == .container { return .volumes }
        return switch disk.use {
        case .media: disk.isCloudInit ? .cloudInitDrive : .discs
        case .firmware: nil
        case .trustedModule: .trustedModule
        case .data, .folder, .unused: .disks
        }
    }

    private func situation(of disk: Disk) -> DiskSituation {
        DiskSituation(
            kind: machine.kind, isOn: machine.load != nil, isBusy: session.isWorking(on: machine), isProtected: file[.isProtected],
            change: file.edited.contains(disk.id) ? .unapplied : file.waiting.contains(disk.id) ? .waitingForRestart : nil,
            hasOtherStorage: !snapshot.destinations(of: disk, in: machine).isEmpty, hasOtherMachine: !snapshot.peers(of: machine).isEmpty
        )
    }
}

extension SystemDriveSheet.Drive {
    /// Why it cannot be added, `nil` when it can.
    fileprivate func obstacle(in configuration: Configuration) -> String? {
        switch self {
        case .firmware where configuration["efidisk0"] != nil, .trustedModule where configuration["tpmstate0"] != nil: "La machine en a déjà un"
        case .firmware: configuration[.firmware] == "ovmf" ? nil : "Avec le micrologiciel UEFI"
        case .trustedModule: nil
        case .cloudInit: configuration.disks.contains(where: \.isCloudInit) ? "La machine en a déjà un" : nil
        }
    }
}

/// How the search finds the drives.
extension OptionEntry {
    fileprivate static let disks = OptionEntry(
        .volume(of: "scsi0"), "Disques", "internaldrive",
        keywords: "disque dur hard disk stockage storage volume scsi virtio sata ide agrandir resize déplacer move cache discard trim ssd iothread aio backup replicate lecture seule débit bandwidth mbps iops série serial"
    )
    fileprivate static let discs = OptionEntry(.media(of: "ide2"), "Lecteur CD/DVD", "opticaldisc", keywords: "iso cdrom image installation éjecter")
    fileprivate static let cloudInitDrive = OptionEntry(.volume(of: "ide2"), "Disque cloud-init", "cloud", keywords: "cloudinit nocloud lecteur drive")
    fileprivate static let trustedModule = OptionEntry(.trustedModuleVersion, "Module TPM", "lock.shield", keywords: "tpmstate0 windows 11 bitlocker")
    fileprivate static let volumes = OptionEntry(
        .volume(of: "rootfs"), "Disque système et volumes", "internaldrive",
        keywords: "disque stockage rootfs mp0 point de montage mount bind dossier partagé agrandir resize déplacer move quota acl noatime backup replicate"
    )
}

import ProxmoxKit
import SwiftUI

/// What the drives of a machine open over its page.
enum DriveSheet: Hashable, Identifiable {
    case newDisk, newDisc, newVolume, newFolder
    case newSystemDrive(SystemDriveSheet.Drive)
    case options(Disk.ID), disc(Disk.ID), plugBack(Disk.ID), grow(Disk.ID), move(Disk.ID), give(Disk.ID)

    var id: Self { self }
}

struct DriveSheetView: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile
    let sheet: DriveSheet

    var body: some View {
        switch sheet {
        case .newDisk: disk(.new)
        case .newVolume: volume(.newVolume)
        case .newFolder: volume(.newFolder)
        case .newDisc: DiscSheet(session: session, snapshot: snapshot, machine: machine, file: file, slot: nil)
        case .disc(let slot): DiscSheet(session: session, snapshot: snapshot, machine: machine, file: file, slot: slot)
        case .newSystemDrive(let drive): SystemDriveSheet(snapshot: snapshot, machine: machine, file: file, drive: drive)
        case .options(let slot): if machine.kind == .container { volume(.change(slot)) } else { disk(.change(slot)) }
        case .plugBack(let slot): if machine.kind == .container { volume(.plugBack(slot)) } else { disk(.plugBack(slot)) }
        case .grow(let slot):
            if let disk = file.configuration.disk(slot) { GrowSheet(session: session, snapshot: snapshot, machine: machine, disk: disk) }
        case .move(let slot):
            if let disk = file.configuration.disk(slot) { MoveSheet(session: session, machine: machine, disk: disk, storages: snapshot.destinations(of: disk, in: machine)) }
        case .give(let slot):
            if let disk = file.configuration.disk(slot) { GiveSheet(session: session, machine: machine, disk: disk, others: snapshot.peers(of: machine)) }
        }
    }

    private func disk(_ purpose: DiskSheet.Purpose) -> DiskSheet {
        DiskSheet(session: session, snapshot: snapshot, machine: machine, file: file, purpose: purpose)
    }

    private func volume(_ purpose: VolumeSheet.Purpose) -> VolumeSheet {
        VolumeSheet(session: session, snapshot: snapshot, machine: machine, file: file, purpose: purpose)
    }
}

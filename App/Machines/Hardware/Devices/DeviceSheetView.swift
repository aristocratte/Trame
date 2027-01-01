import ProxmoxKit
import SwiftUI

/// What the devices of a machine open over its page.
enum DeviceSheet: Hashable, Identifiable {
    case new(DeviceKind)
    case device(Device)

    var id: Self { self }
}

struct DeviceSheetView: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let sheet: DeviceSheet

    var body: some View {
        switch sheet {
        case .new(let kind): form(for: kind, draft: .newDevice(kind, in: file.inventory.everything), isNew: true)
        case .device(let device): form(for: device.kind, draft: PartDraft(slot: device.id, in: file.configuration), isNew: false)
        }
    }

    @ViewBuilder private func form(for kind: DeviceKind, draft: PartDraft, isNew: Bool) -> some View {
        switch kind {
        case .usb: USBSheet(session: session, machine: machine, file: file, draft: draft, isNew: isNew)
        case .pci: PCISheet(session: session, machine: machine, file: file, draft: draft, isNew: isNew)
        case .serialPort, .parallelPort: PortSheet(kind: kind, file: file, draft: draft, isNew: isNew)
        case .soundCard: SoundCardSheet(file: file, isNew: isNew, draft: draft)
        case .randomSource: RandomSourceSheet(file: file, isNew: isNew, draft: draft)
        case .watchdog: WatchdogSheet(file: file, isNew: isNew, offersModels: !session.version.isAtLeast("9.2"), draft: draft)
        case .sharedFolder: SharedFolderSheet(session: session, machine: machine, file: file, draft: draft, isNew: isNew)
        case .node: NodeDeviceSheet(file: file, draft: draft, isNew: isNew)
        }
    }
}

extension PartDraft {
    /// Set up as Proxmox suggests.
    nonisolated static func newDevice(_ kind: DeviceKind, in configuration: Configuration) -> PartDraft {
        let text: String? = switch kind {
        case .serialPort: "socket"
        case .soundCard: "device=ich9-intel-hda,driver=spice"
        case .randomSource: "/dev/urandom,max_bytes=1024,period=1000"
        case .watchdog: "model=i6300esb,action=reset"
        case .usb, .pci, .parallelPort, .sharedFolder, .node: nil
        }
        return PartDraft(slot: kind.freeSlot(in: configuration) ?? "", text: text)
    }
}

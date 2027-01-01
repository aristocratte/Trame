import ProxmoxKit
import SwiftUI

/// What is plugged into a machine besides its disks and its network cards. Most have nothing.
struct DevicesBlock: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    @State private var sheet: DeviceSheet?

    static func entries(for kind: Machine.Kind) -> [OptionEntry] { DeviceKind.offered(to: kind).map(\.entry) }

    var body: some View {
        let devices = file.inventory.everything.devices(in: machine.kind)
        Block(title: "Périphériques", detail: devices.isEmpty ? "Aucun" : String(devices.count)) {
            if !devices.isEmpty {
                VStack(spacing: 2) {
                    ForEach(devices) { device in row(device).found(by: [device.kind.entry]) }
                }
            }
        } actions: {
            Group {
                if machine.kind == .container {
                    Button { sheet = .new(.node) } label: { Label("Ajouter", systemImage: "plus") }.buttonStyle(.secondary)
                } else {
                    AddMenu {
                        ForEach(offered, id: \.self) { kind in
                            CommandItem(title: "\(kind.title)…", symbol: kind.symbol, obstacle: kind.freeSlot(in: file.inventory.everything) == nil ? "La machine en a déjà" : nil) { sheet = .new(kind) }
                        }
                    }
                }
            }
            .invites(to: offered.filter { kind in !devices.contains { $0.kind == kind } }.map(\.entry))
        }
        .sheet(item: $sheet) { DeviceSheetView(session: session, machine: machine, file: file, sheet: $0) }
    }

    private func row(_ device: Device) -> some View {
        let identity = DeviceIdentity(device, in: file.inventory.everything, on: session.offers[machine.node])
        let isScreen = file[.display] == device.id
        return PartRow(file: file, option: device.id, symbol: device.kind.symbol, title: identity.title, details: identity.facts) {
            EmptyView()
        } actions: {
            IconButton(symbol: "slider.horizontal.3", title: "Options") { sheet = .device(device) }
            IconButton(symbol: "xmark", title: isScreen ? "Sert d’écran à la machine" : "Retirer") { withAnimation(Motion.state) { file[device.id] = nil } }
                .disabled(isScreen)
        }
    }

    private var offered: [DeviceKind] {
        DeviceKind.offered(to: machine.kind).filter { $0 != .sharedFolder || session.version.isAtLeast("8.4") }
    }
}

extension DeviceKind {
    /// How the search finds it.
    var entry: OptionEntry {
        switch self {
        case .usb: OptionEntry(.usbDevice(of: "usb0"), title, symbol, keywords: "usb0 passthrough clé zigbee spice")
        case .pci: OptionEntry(.pciDevice(of: "hostpci0"), title, symbol, keywords: "hostpci passthrough gpu carte graphique vfio mdev iommu")
        case .serialPort: OptionEntry(.serialPort(of: "serial0"), title, symbol, keywords: "serial console socket ttyS0")
        case .parallelPort: OptionEntry(.serialPort(of: "parallel0"), title, symbol, keywords: "parallel parport imprimante")
        case .soundCard: OptionEntry(.soundCard, title, symbol, keywords: "audio audio0 hda")
        case .randomSource: OptionEntry(.randomSource, title, symbol, keywords: "rng rng0 virtio entropie urandom hwrng")
        case .watchdog: OptionEntry(.watchdogAction, title, symbol, keywords: "watchdog i6300esb redémarrer bloquée")
        case .sharedFolder: OptionEntry(.sharedFolder(of: "virtiofs0"), title, symbol, keywords: "virtiofs virtio-fs partage directory mapping")
        case .node: OptionEntry(.devicePath(of: "dev0"), title, symbol, keywords: "dev0 device passthrough gpu dri renderD128 ttyUSB0 usb zigbee tun")
        }
    }
}

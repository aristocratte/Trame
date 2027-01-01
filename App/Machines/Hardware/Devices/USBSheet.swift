import ProxmoxKit
import SwiftUI

/// A USB device of the server, or of whoever looks at the screen, handed to a virtual machine.
struct USBSheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let isNew: Bool

    @State private var draft: PartDraft
    @State private var source: DeviceSource

    init(session: ServerSession, machine: Machine, file: MachineFile, draft: PartDraft, isNew: Bool) {
        (self.session, self.machine, self.file, self.isNew) = (session, machine, file, isNew)
        _draft = State(initialValue: draft)
        _source = State(initialValue: DeviceSource(of: draft))
    }

    var body: some View {
        SheetFrame(title: "Périphérique USB", symbol: DeviceKind.usb.symbol, confirmation: isNew ? "Ajouter" : "Valider", isReady: DeviceSourceField.check(source, for: .usb) == .valid) {
            source.write(in: &draft)
            file.plug(draft)
        } content: {
            DeviceSourceField(kind: .usb, devices: session.offers[machine.node]?.usbDevices ?? [], source: $source)
            SwitchRow(OptionEntry(.isUSB3(draft.slot), "USB 3", "bolt"), isOn: $draft.setting { .isUSB3($0) })
                .help("Sans effet sur un système récent\u{00A0}: tout y passe déjà par un contrôleur USB 3.")
        }
        .environment(nil as MachineFile?)
    }
}

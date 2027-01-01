import ProxmoxKit
import SwiftUI

/// The bus and the slot of a drive. Both have been chosen already, and can be changed.
struct SlotField: View {
    let slots: DriveSlots
    @Binding var slot: String
    var buses = DiskBus.allCases

    var body: some View {
        let bus = DiskBus(slot: slot) ?? .scsi
        HStack(spacing: 8) {
            Segments(choices: buses.filter { !offered(on: $0).isEmpty }.map { Choice($0, $0.title) }, selection: Binding { bus } set: { new in
                if new != bus, let first = slots.free(on: new).first { slot = first }
            })
            PickerField(title: "Emplacement", selection: $slot, choices: offered(on: bus).map { Choice($0, $0) })
                .frame(width: 108)
        }
    }

    /// The slot it has belongs to it, even when it is already written in the machine.
    private func offered(on bus: DiskBus) -> [String] {
        bus.slots.filter { $0 == slot || slots.taken[$0] == nil }
    }
}

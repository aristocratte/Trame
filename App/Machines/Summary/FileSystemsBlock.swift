import ProxmoxKit
import SwiftUI

/// How full the disks of a virtual machine are, as its system sees them.
struct FileSystemsBlock: View {
    let report: GuestReport

    var body: some View {
        // Nobody writes on the one its firmware starts from.
        let shown = report.fileSystems.filter { !["/boot/efi", "/efi"].contains($0.path) }
        if !shown.isEmpty {
            Block(title: "Espace disque") {
                LazyVGrid(columns: [GridItem(shown.count == 1 ? .flexible() : .adaptive(minimum: 220), spacing: 28)], spacing: 16) {
                    ForEach(shown) { system in
                        RoomGauge(name: system.path, room: Amount.text(system.usage.used, of: system.usage.total), usage: system.usage).help(system.kind)
                    }
                }
            }
        }
    }
}

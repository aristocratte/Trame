import ProxmoxKit
import SwiftUI

extension Navigator {
    /// Goes to a setting of a machine and lights it.
    func show(_ entry: OptionEntry.ID, of machine: Machine.ID, on tab: MachineTab, under spotlight: Spotlight) {
        open(.machine(machine), tab: tab)
        Task {
            // Its page has to be there to be scrolled.
            try? await Task.sleep(for: .milliseconds(120))
            await spotlight.show(entry)
        }
    }
}

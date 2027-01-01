import SwiftUI

/// What the menu bar offers for the machine on show.
struct MachineMenu {
    let families: [[MachineCommand]]
    let allows: (MachineCommand) -> Bool
    let ask: (MachineCommand) -> Void
}

extension FocusedValues {
    /// `nil` when the page is not about a machine.
    @Entry var machineMenu: MachineMenu?
}

struct MachineMenuCommands: Commands {
    @FocusedValue(\.machineMenu) private var menu

    var body: some Commands {
        CommandMenu("Machine") {
            if let menu {
                ForEach(menu.families, id: \.self) { family in
                    Section {
                        ForEach(family) { command in
                            Button(command.menuTitle, systemImage: command.symbol) { menu.ask(command) }
                                .keyboardShortcut(command.shortcut)
                                .disabled(!menu.allows(command))
                        }
                    }
                }
            } else {
                Button("Aucune machine à l’écran") {}.disabled(true)
            }
        }
    }
}

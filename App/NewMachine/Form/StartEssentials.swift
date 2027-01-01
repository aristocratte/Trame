import ProxmoxKit
import SwiftUI

/// What happens once the machine is made, and each time its server starts.
struct StartEssentials: View {
    @Bindable var draft: NewMachine

    private static let after = OptionEntry("after", in: "start", "Démarrer une fois créée", "play")
    private static let console = OptionEntry(.consoleMode, "Console sans identifiants", "terminal")

    var body: some View {
        let file = draft.file
        Block(title: "Démarrage") {
            VStack(spacing: 2) {
                SwitchRow(Self.after, isOn: $draft.startsAfter)
                // As the page of the options describes it.
                ForEach(StartupBlock.entries(for: draft.kind).filter { $0.id == Setting.startsAtBoot.id }) { SwitchRow($0, isOn: file.binding(.startsAtBoot)) }
                if draft.kind == .container {
                    SwitchRow(Self.console, isOn: Binding { file[.consoleMode] == ConsoleMode.shell.rawValue } set: { isOpen in
                        file[.consoleMode] = (isOpen ? ConsoleMode.shell : .terminal).rawValue
                    })
                    .help("Qui peut ouvrir la console y est alors root.")
                }
                Spacer(minLength: 0)
            }
        }
    }
}

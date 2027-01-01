import ProxmoxKit
import SwiftUI

/// Where one lands when the console of a container opens.
struct ContainerConsoleBlock: View, OptionHolder {
    let file: MachineFile

    private static let mode = OptionEntry(.consoleMode, "Console", "terminal", keywords: "cmode tty shell console mode")
    private static let terminals = OptionEntry(.terminalCount, "Terminaux", "rectangle.stack", keywords: "tty terminal count nombre")
    private static let device = OptionEntry(.hasConsole, "Console système", "apple.terminal", keywords: "console /dev/console")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .container ? [mode, terminals, device] : []
    }

    var body: some View {
        let current = ConsoleMode(rawValue: file[.consoleMode])
        Block(title: Self.mode.title) {
            VStack(alignment: .leading, spacing: 12) {
                EvenRows {
                    ForEach(ConsoleMode.allCases, id: \.self) { mode in
                        ChoiceCard(title: mode.title, isSelected: mode == current) {
                            file[.consoleMode] = mode.rawValue
                        } picture: {
                            ConsolePicture(mode: mode, isChosen: mode == current)
                        }
                        .help(mode.use)
                    }
                }
                .found(as: Self.mode)
                OptionGrid {
                    OptionRow(Self.terminals) {
                        Text(String(file[.terminalCount])).font(.label).monospacedDigit().foregroundStyle(Theme.ink).contentTransition(.numericText())
                        StepButtons(title: Self.terminals.title, value: count, step: 1, range: 0...6)
                    }
                    SwitchRow(Self.device, isOn: file.binding(.hasConsole))
                        .help("Donne au conteneur /dev/console, où le système écrit ses messages.")
                }
            }
        } actions: {
            TitleMark(Self.mode)
        }
    }

    private var count: Binding<Double> {
        Binding { Double(file[.terminalCount]) } set: { count in withAnimation(Motion.state) { file[.terminalCount] = Int(count) } }
    }
}

extension ConsoleMode {
    /// When to choose it, in one sentence.
    fileprivate var use: String {
        switch self {
        case .terminal: "Un des terminaux du conteneur, où l’on s’identifie."
        case .console: "La console du système, avec les messages de son démarrage."
        case .shell: "Directement une ligne de commande, en root et sans mot de passe."
        }
    }
}

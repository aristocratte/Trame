import AppKit
import RemoteScreenKit
import SwiftUI
import TerminalKit

/// What can be done with a console. Named when there is room for it.
struct ConsoleTools: View {
    let face: ConsoleCall.Face
    let place: Consoles.Place
    let areNamed: Bool

    var body: some View {
        switch face {
        case .terminal(let terminal, _): TerminalTools(terminal: terminal, areNamed: areNamed)
        case .screen(let screen): ScreenTools(screen: screen, place: place, areNamed: areNamed)
        }
    }
}

struct TerminalTools: View {
    let terminal: Terminal
    let areNamed: Bool
    @AppStorage(ConsoleHabit.typeSize) private var typeSize = TerminalLook.usualSize

    var body: some View {
        ToolButton(title: "Copier", symbol: "square.on.square", isNamed: areNamed) {
            guard let text = terminal.selectedText else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        .disabled(!terminal.hasSelection)
        PasteTool(isNamed: areNamed) { terminal.paste($0) }
        ToolButton(title: "Chercher", symbol: "magnifyingglass", isNamed: areNamed) { terminal.search = terminal.search == nil ? "" : nil }
            .keyboardShortcut("f")
        ToolButton(title: "Effacer", symbol: "eraser", isNamed: areNamed) { terminal.clear() }
            .help("Vide le terminal, sans rien changer dans la machine")
        IconButton(symbol: "textformat.size.smaller", title: "Texte plus petit (⌘−)", isFilled: false) { typeSize -= 1 }
            .keyboardShortcut("-")
            .disabled(typeSize <= TerminalLook.sizes.lowerBound)
        IconButton(symbol: "textformat.size.larger", title: "Texte plus grand (⌘+)", isFilled: false) { typeSize += 1 }
            .keyboardShortcut("+")
            .disabled(typeSize >= TerminalLook.sizes.upperBound)
    }
}

private struct ScreenTools: View {
    let screen: RemoteScreen
    let areNamed: Bool
    @AppStorage private var isAmerican: Bool
    @AppStorage(ConsoleHabit.fitsScreen) private var fits = true

    init(screen: RemoteScreen, place: Consoles.Place, areNamed: Bool) {
        (self.screen, self.areNamed) = (screen, areNamed)
        _isAmerican = AppStorage(wrappedValue: false, ConsoleHabit.americanKeyboard(at: place))
    }

    var body: some View {
        if areNamed {
            Button(KeyCombination.controlAltDelete.title) { screen.press(KeyCombination.controlAltDelete.keys) }
                .buttonStyle(.quiet)
        }
        Menu {
            ForEach(areNamed ? KeyCombination.others : [[.controlAltDelete]] + KeyCombination.others, id: \.self) { family in
                Section {
                    ForEach(family) { combination in Button(combination.title) { screen.press(combination.keys) } }
                }
            }
            Picker("Clavier de la machine", selection: $isAmerican) {
                Text("Comme celui du Mac").tag(false)
                Text("Américain (QWERTY)").tag(true)
            }
        } label: {
            Label("Clavier", systemImage: "keyboard")
        }
        .menuStyle(.button)
        .buttonStyle(ToolStyle(isNamed: areNamed))
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Touches que le Mac garde pour lui, ou n’a pas")
        .onChange(of: isAmerican, initial: true) { screen.keyboard = isAmerican ? .american : .likeThisMac }
        // Letter by letter: a long text takes its time.
        if screen.isTyping {
            ToolButton(title: "Arrêter", symbol: "stop.fill", isNamed: areNamed) { screen.stopTyping() }
        } else {
            PasteTool(isNamed: areNamed) { screen.type($0) }
        }
        if areNamed {
            Segments(choices: [Choice(true, "Ajusté"), Choice(false, "100\u{00A0}%")], selection: $fits)
                .padding(.horizontal, 6)
        } else {
            ToolButton(
                title: fits ? "Taille réelle" : "Ajuster à la fenêtre", symbol: fits ? "1.magnifyingglass" : "arrow.up.left.and.down.right.magnifyingglass", isNamed: false
            ) { fits.toggle() }
        }
    }
}

/// How somebody likes their consoles, from one launch to the next.
nonisolated enum ConsoleHabit {
    static let typeSize = "console.typeSize"
    static let fitsScreen = "console.fitsScreen"
    /// Each machine has its own keyboard, and never says which: most systems have an American one until they are installed.
    static func americanKeyboard(at place: Consoles.Place) -> String { "console.american.\(place.server).\(place.machine)" }
}

/// One thing to do with a console: in words, or as a symbol alone where there is no room for them.
struct ToolButton: View {
    let title: String
    let symbol: String
    let isNamed: Bool
    let action: () -> Void

    var body: some View {
        if isNamed {
            Button(action: action) { Label(title, systemImage: symbol) }.buttonStyle(.quiet)
        } else {
            IconButton(symbol: symbol, title: title, isFilled: false, action: action)
        }
    }
}

/// For the buttons the system makes, and those that open a menu.
private struct ToolStyle: ButtonStyle {
    let isNamed: Bool

    func makeBody(configuration: Configuration) -> some View {
        if isNamed { ActionButtonStyle(kind: .quiet).makeBody(configuration: configuration) } else { Symbol(configuration: configuration) }
    }

    private struct Symbol: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .labelStyle(.iconOnly)
                .modifier(IconFace(isFilled: false, isHovered: isHovered))
                .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        }
    }
}

/// The button of the system: with any other, macOS asks whether the app may read the clipboard.
private struct PasteTool: View {
    let isNamed: Bool
    let paste: (String) -> Void

    var body: some View {
        PasteButton(payloadType: String.self) { if let text = $0.first { paste(text) } }
            .buttonStyle(ToolStyle(isNamed: isNamed))
            .help("Coller")
    }
}

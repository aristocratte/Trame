import SwiftUI
import TerminalKit

/// Looks for something in a terminal, over a corner of it.
struct TerminalFinder: View {
    let terminal: Terminal
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .padding(.horizontal, 6)
            TextField("Chercher dans le terminal", text: Binding { terminal.search ?? "" } set: { write($0) }, prompt: Text("Chercher"))
                .textFieldStyle(.plain)
                .font(.text)
                .foregroundStyle(terminal.isSearchInVain ? Theme.danger : Theme.ink)
                .focused($isTyping)
                .onKeyPress(.return, phases: .down) { press in
                    terminal.findNext(goingDown: press.modifiers.contains(.shift))
                    return .handled
                }
                .frame(width: 190)
            IconButton(symbol: "chevron.up", title: "Plus haut (⏎)", isFilled: false) { terminal.findNext() }
                .keyboardShortcut("g")
            IconButton(symbol: "chevron.down", title: "Plus bas (⇧⏎)", isFilled: false) { terminal.findNext(goingDown: true) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
            IconButton(symbol: "xmark", title: "Fermer", isFilled: false) { terminal.search = nil }
        }
        .padding(4)
        .background(Theme.block, in: .rect(cornerRadius: Radius.control + 4))
        .overlay { RoundedRectangle(cornerRadius: Radius.control + 4).strokeBorder(Theme.control, lineWidth: 1) }
        .padding(12)
        // Only from here: in the terminal, Escape is for the machine.
        .onExitCommand { terminal.search = nil }
        .task { isTyping = true }
    }

    /// A field that goes away writes once more what it held: it would come back at once.
    private func write(_ text: String) {
        if terminal.search != nil { terminal.search = text }
    }
}

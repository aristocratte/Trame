import SwiftUI

/// Shows a terminal and takes the keyboard for it: once it is clicked, or when `focused(_:)` says so.
public struct TerminalView: View {
    private let terminal: Terminal
    private let style: TerminalStyle

    public init(_ terminal: Terminal, style: TerminalStyle) {
        (self.terminal, self.style) = (terminal, style)
    }

    public var body: some View {
        // Another terminal is another view: nothing of the first one has to stay.
        Surface(terminal: terminal, style: style).id(ObjectIdentifier(terminal))
    }
}

private struct Surface: NSViewRepresentable {
    let terminal: Terminal
    let style: TerminalStyle

    func makeNSView(context: Context) -> TerminalSurface { TerminalSurface(terminal, outfit(context)) }
    func updateNSView(_ surface: TerminalSurface, context: Context) { surface.wear(outfit(context)) }

    private func outfit(_ context: Context) -> TerminalSurface.Outfit {
        TerminalSurface.Outfit(
            colors: Colors(style, in: context.environment), fontSize: min(max(style.fontSize, 4), 72), margin: max(style.margin, 0).rounded()
        )
    }
}

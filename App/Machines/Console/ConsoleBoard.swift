import ProxmoxKit
import SwiftUI

/// A console on a page, in its frame: which one it is and what can be done with it above, the machine itself below.
struct ConsoleBoard<Aside: View>: View {
    let desk: ConsoleDesk
    let openWindow: () -> Void
    let errand: (ConsoleNotice.Step) -> ConsoleDeed?
    /// Before the tools, as long as the console is there.
    @ViewBuilder let aside: Aside

    @State private var hasKeyboard = false
    @Environment(\.appearsActive) private var isInFront

    var body: some View {
        ConsoleFrame(isLit: hasKeyboard && isInFront && desk.standing == .live) {
            if !desk.standing.isOutOfReach {
                HStack(spacing: 12) {
                    ConsoleChoice(desk: desk)
                    if let remark = desk.remark {
                        Text(remark)
                            .font(.text)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if desk.standing == .live, let call = desk.call {
                        aside
                        ViewThatFits(in: .horizontal) {
                            tools(for: call, areNamed: true)
                            tools(for: call, areNamed: false)
                        }
                        .transition(.opacity)
                    }
                }
                .frame(height: 30)
                .padding(10)
            }
        } screen: {
            ConsoleScreen(desk: desk, hasKeyboard: $hasKeyboard, errand: errand)
        }
    }

    private func tools(for call: ConsoleCall, areNamed: Bool) -> some View {
        HStack(spacing: areNamed ? 0 : 4) {
            ConsoleTools(face: call.face, place: desk.place, areNamed: areNamed)
            ToolButton(title: "Ouvrir dans une fenêtre", symbol: "macwindow.on.rectangle", isNamed: areNamed, action: openWindow)
        }
    }
}

/// A console and what goes with it, on one surface that is dark in both themes.
struct ConsoleFrame<Strip: View, Screen: View>: View {
    /// As a field is while one types in it.
    var isLit = false
    @ViewBuilder let strip: Strip
    @ViewBuilder let screen: Screen

    var body: some View {
        VStack(spacing: 0) {
            strip
            screen.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(TerminalLook.color(TerminalLook.background))
        .environment(\.colorScheme, .dark)
        .clipShape(.rect(cornerRadius: Radius.block))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.block)
                .strokeBorder(Theme.accent.mix(with: TerminalLook.color(TerminalLook.background), by: 0.35), lineWidth: 1.5)
                .opacity(isLit ? 1 : 0)
                .animation(Motion.hover, value: isLit)
                .allowsHitTesting(false)
        }
    }
}

/// Which console is on show, among those of the machine.
struct ConsoleChoice: View {
    let desk: ConsoleDesk

    var body: some View {
        if desk.hasChoice, let ways = desk.offer.value?.ways {
            Segments(choices: ways.map { Choice($0.kind, $0.kind.title) }, selection: Binding { desk.way.value?.kind ?? ways[0].kind } set: { desk.console.choice = $0 })
        } else if let way = desk.way.value {
            Text(way.kind.title)
                .font(.blockTitle)
                .foregroundStyle(Theme.ink)
                .padding(.leading, 8)
        }
    }
}

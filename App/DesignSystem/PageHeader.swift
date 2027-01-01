import SwiftUI

/// What the page is about, how it is, and what can be done to it as a whole. The same place on every page.
struct PageHeader<Tile: View, Commands: View>: View {
    let title: String
    var state: (text: String, color: Color)?
    /// Under the name, one after the other.
    let facts: [String]
    @ViewBuilder let tile: Tile
    @ViewBuilder let commands: Commands

    var body: some View {
        HStack(spacing: 14) {
            tile
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.pageTitle)
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                    if let state { StateText(text: state.text, color: state.color).layoutPriority(1) }
                }
                Text(facts.joined(separator: "   "))
                    .font(.text)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 16)
            HStack(spacing: 8) { commands }
                .layoutPriority(1)
        }
        .padding(.horizontal, Spacing.page)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .background { Theme.page.gesture(WindowDragGesture()) }
    }
}

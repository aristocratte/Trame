import SwiftUI

extension View {
    /// Where the search of the app leads for these options: it lights up for a moment. For several at once, unlike `found(as:)`.
    func found(by entries: [OptionEntry]) -> some View {
        modifier(FoundParts(entries: entries, margin: EdgeInsets(top: 0, leading: -10, bottom: 0, trailing: -10)))
    }

    /// On the button that adds them, when what the search is for is not there yet.
    func invites(to entries: [OptionEntry]) -> some View {
        modifier(FoundParts(entries: entries, margin: EdgeInsets(top: -5, leading: -5, bottom: -5, trailing: -5)))
    }
}

private struct FoundParts: ViewModifier {
    let entries: [OptionEntry]
    let margin: EdgeInsets
    @Environment(Spotlight.self) private var spotlight: Spotlight?

    func body(content: Content) -> some View {
        let isFound = entries.contains { $0.id == spotlight?.entry }
        content
            .background {
                ZStack {
                    // One place to scroll to for each.
                    ForEach(entries) { Color.clear.id($0.id) }
                    RoundedRectangle(cornerRadius: Radius.tile)
                        .fill(Theme.accent.mix(with: Theme.block, by: 0.78))
                        .opacity(isFound ? 1 : 0)
                }
                .padding(margin)
            }
            .animation(Motion.layout, value: isFound)
    }
}

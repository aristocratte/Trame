import SwiftUI

/// What is rarely touched, under one plain row until it is wanted.
///
/// It opens by itself when the search leads to something it holds, and comes into view when it opens in a sheet.
struct AdvancedFold<Content: View>: View {
    /// What the search can find inside.
    var entries: [OptionEntry] = []
    /// Those that are not as usual: their names show while it is folded.
    var used: [OptionEntry] = []
    @ViewBuilder let content: Content

    @State private var isOpen = false
    @State private var isHovered = false
    @Namespace private var place
    @Environment(\.sheetScroll) private var sheetScroll
    @Environment(Spotlight.self) private var spotlight: Spotlight?

    var body: some View {
        // From the first moment, so that the page can scroll to the row that is wanted.
        let isShown = isOpen || isWanted
        VStack(alignment: .leading, spacing: 12) {
            Button { toggle(from: isShown) } label: {
                HStack(spacing: 8) {
                    Text("Avancé").font(.label)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(isShown ? 90 : 0))
                    if !isShown {
                        Text(used.map(\.title).joined(separator: ", ")).font(.text).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(isHovered || isShown ? Theme.ink : Theme.secondary)
                .lineLimit(1)
                .frame(height: 30)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
            .accessibilityValue(isShown ? "Ouvert" : "Fermé")
            .id(place)
            if isShown {
                VStack(alignment: .leading, spacing: 20) { content }
                    .transition(.opacity)
            }
        }
        .onChange(of: isWanted, initial: true) { if isWanted { isOpen = true } }
    }

    private var isWanted: Bool { entries.contains { $0.id == spotlight?.entry } }

    private func toggle(from isShown: Bool) {
        withAnimation(Motion.layout) {
            isOpen = !isShown
        } completion: {
            // Not before: the sheet has to make room for it.
            if isOpen { withAnimation(Motion.layout) { sheetScroll?.scrollTo(place, anchor: .top) } }
        }
    }
}

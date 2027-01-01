import SwiftUI

/// The machine as it is, and what is about to take its place. What is lost is in red.
struct BeforeAfter: View {
    struct Side {
        let symbol: String
        let title: String
        let facts: [String]
    }

    let machineSymbol: String
    let losses: [String]
    /// What is not lost, when that is worth saying.
    var remainder: String?
    let after: Side

    var body: some View {
        HStack(spacing: 10) {
            panel(Side(symbol: machineSymbol, title: "Maintenant", facts: [remainder].compactMap(\.self)), tint: Theme.danger, losses: losses)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .accessibilityLabel("remplacée par")
            panel(after, tint: Theme.accent)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func panel(_ side: Side, tint: Color, losses: [String] = []) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            IconTile(symbol: side.symbol, tint: tint, side: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(side.title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Group {
                    ForEach(losses, id: \.self) { Text($0).foregroundStyle(Theme.danger) }
                    ForEach(side.facts, id: \.self) { Text($0).foregroundStyle(Theme.secondary) }
                }
                .font(.small)
            }
        }
        .monospacedDigit()
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
        .accessibilityElement(children: .combine)
    }
}

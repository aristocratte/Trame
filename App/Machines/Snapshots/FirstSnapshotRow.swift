import SwiftUI

/// Where the first snapshot will be on the line.
struct FirstSnapshotRow: View {
    /// When the machine was created, if it remembers.
    let birth: Date?
    let take: () -> Void

    var body: some View {
        LineageRow(laneCount: 1, arriving: [.init(lane: 0, isPast: false)], leaving: birth == nil ? nil : .init(lane: 0, isPast: false)) {
            IconTile(symbol: "camera", tint: Theme.accent)
        } content: {
            Button("Prendre le premier instantané", action: take)
                .buttonStyle(.primary)
        }
        if let birth {
            LineageRow(laneCount: 1, arriving: [.init(lane: 0, isPast: false)], reach: 5) {
                Circle().fill(Theme.track).frame(width: 10, height: 10)
            } content: {
                HStack(spacing: 14) {
                    Text("Création").font(.label).foregroundStyle(Theme.ink)
                    Text(birth.precise).font(.small).foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

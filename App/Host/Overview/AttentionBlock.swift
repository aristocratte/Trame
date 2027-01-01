import ProxmoxKit
import SwiftUI

/// What deserves a look on the server, each with the way to settle it.
struct AttentionBlock: View {
    let points: [Attention]
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Block(title: "À surveiller") {
            VStack(spacing: 2) {
                ForEach(points) { point in
                    ListRow(symbol: point.symbol, tint: Theme.warning, title: point.title, detail: point.detail) {
                        Button(point.remedy) { open(point) }.buttonStyle(.secondary)
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private func open(_ point: Attention) {
        if case .failedTask(let task) = point.subject { navigator.open(.tasks, on: task) } else { navigator.open(point.place, tab: point.tab) }
    }
}

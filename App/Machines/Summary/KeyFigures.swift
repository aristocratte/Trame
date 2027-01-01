import ProxmoxKit
import SwiftUI

/// What the machine takes now. The one chosen is drawn below over time.
struct KeyFigures: View {
    let machine: Machine
    let lastHour: [UsageSample]
    let now: Date
    @Binding var selection: Metric

    var body: some View {
        HStack(spacing: Spacing.block) {
            ForEach(Metric.allCases) { metric in
                let figure = UsageFigure(metric, of: machine, lastHour: lastHour, now: now)
                KeyFigure(
                    title: metric.title, symbol: metric.symbol, value: figure.value, note: figure.note, share: figure.share, color: metric.color,
                    isSelected: selection == metric
                ) {
                    withAnimation(Motion.layout) { selection = metric }
                }
                .help(figure.reference ?? "")
            }
        }
    }
}

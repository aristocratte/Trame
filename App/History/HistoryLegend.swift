import SwiftUI

/// What each line comes to over the period.
struct HistoryLegend: View {
    let metric: Metric
    let trace: UsageTrace

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 28) {
                ForEach(metric.lines) { line in HStack(spacing: 14) { entry(line) } }
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                ForEach(metric.lines) { line in GridRow { entry(line) } }
            }
        }
        .font(.small)
        .monospacedDigit()
        .lineLimit(1)
    }

    @ViewBuilder private func entry(_ line: UsageLine) -> some View {
        if metric.lines.count > 1 {
            HStack(spacing: 6) {
                LineKey(color: line.color)
                Text(line.name).foregroundStyle(Theme.ink)
            }
        }
        figure("Moyenne", trace.average(of: line.value))
        figure("Pic", trace.peak(of: line.value))
    }

    private func figure(_ title: String, _ value: Double) -> some View {
        HStack(spacing: 5) {
            Text(title).foregroundStyle(Theme.secondary)
            Text(metric.text(value))
                .fontWeight(.medium)
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
        }
    }
}

/// The colour of a line, next to its name.
struct LineKey: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2.5).fill(color).frame(width: 8, height: 8)
    }
}

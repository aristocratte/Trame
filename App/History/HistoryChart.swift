import Charts
import ProxmoxKit
import SwiftUI

/// The lines of one measure. Pointing at a moment reads it.
struct HistoryChart: View {
    let metric: Metric
    let trace: UsageTrace
    /// The last measure is the present, and a dot says so.
    let isLive: Bool
    @State private var pointed: Date?

    init(metric: Metric, trace: UsageTrace, isLive: Bool, pointed: Date? = nil) {
        (self.metric, self.trace, self.isLive) = (metric, trace, isLive && trace.isFresh)
        _pointed = State(initialValue: pointed)
    }

    var body: some View {
        let scale = metric.scale(for: trace)
        VStack(alignment: .leading, spacing: 18) {
            HistoryLegend(metric: metric, trace: trace)
                // What is pointed at takes its place.
                .opacity(pointed == nil ? 1 : 0)
            chart(scale)
        }
        .animation(Motion.hover, value: pointed == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.title), \(trace.span.title)")
        .accessibilityValue(summary)
    }

    private var summary: String {
        metric.lines.map { line in
            "\(line.name), \(metric.text(trace.average(of: line.value))) en moyenne, pic à \(metric.text(trace.peak(of: line.value)))"
        }
        .joined(separator: ". ")
    }

    /// Drawn in shares of its width and of its height: the axes stay where they are while a line bends into the next.
    private func chart(_ scale: UsageScale) -> some View {
        Chart {
            ForEach(metric.lines) { line in
                ForEach(trace.points) { point in
                    let x = PlottableValue.value("Moment", trace.position(of: point.sample.date))
                    let y = PlottableValue.value("Valeur", line.value(point.sample) / scale.ceiling)
                    let stretch = PlottableValue.value("Ligne", "\(line.id) \(point.stretch)")
                    if line.id == .main {
                        AreaMark(x: x, y: y, series: stretch, stacking: .unstacked)
                            .foregroundStyle(line.color.opacity(0.08))
                    }
                    LineMark(x: x, y: y, series: stretch)
                        .foregroundStyle(line.color)
                        .lineStyle(StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                }
                .interpolationMethod(.monotone)
                ForEach(trace.loners) { point in
                    PointMark(x: .value("Moment", trace.position(of: point.sample.date)), y: .value("Valeur", line.value(point.sample) / scale.ceiling))
                        .foregroundStyle(line.color)
                        .symbolSize(14)
                }
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: 0...1)
        .chartYScale(domain: 0...1)
        .chartXAxis {
            let ticks = trace.span.ticks(in: trace.interval)
            AxisMarks(values: ticks.map(trace.position)) { value in
                AxisValueLabel(anchor: .topLeading, horizontalSpacing: 0, verticalSpacing: 9) {
                    // As narrow as a mark, it is centred on it: a chart only knows how to put a label on one side.
                    AxisText(trace.span.label(of: ticks[value.index])).frame(width: 1)
                }
            }
        }
        .chartYAxis {
            let names = scale.marks.map { $0 == 0 ? "0" : metric.text($0) }
            AxisMarks(position: .leading, values: scale.marks.map { $0 / scale.ceiling }) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Theme.control)
                AxisValueLabel(anchor: .trailing, horizontalSpacing: 14) {
                    // All as wide as the widest, so that they start under the title.
                    ZStack(alignment: .leading) {
                        ForEach(names, id: \.self) { AxisText($0).hidden() }
                        AxisText(names[value.index])
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let plot = proxy.plotFrame.map({ geometry[$0] }) {
                    HistoryPointer(metric: metric, trace: trace, ceiling: scale.ceiling, isLive: isLive, pointed: $pointed)
                        .frame(width: plot.width, height: plot.height)
                        .offset(x: plot.minX, y: plot.minY)
                }
            }
        }
    }
}

private struct AxisText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Theme.secondary)
            .lineLimit(1)
            .fixedSize()
    }
}

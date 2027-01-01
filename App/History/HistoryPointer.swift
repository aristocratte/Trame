import SwiftUI

/// The moment under the pointer: a line across the chart, a dot on each of its lines, and what they are worth above it.
struct HistoryPointer: View {
    let metric: Metric
    let trace: UsageTrace
    let ceiling: Double
    let isLive: Bool
    @Binding var pointed: Date?

    /// How far out of the chart it can still be read: its first and last measures are on the very edge, and the hours are under it.
    private static let reach = EdgeInsets(top: 8, leading: 16, bottom: 28, trailing: 16)

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                if isLive, let last = trace.points.last {
                    dots(at: last, in: size).opacity(pointed == nil ? 1 : 0)
                }
                if let pointed {
                    let point = trace.point(at: pointed)
                    let x = trace.position(of: point?.sample.date ?? pointed) * size.width
                    Rectangle()
                        .fill(Theme.muted)
                        .frame(width: 1, height: size.height + 10)
                        .offset(x: x - 0.5, y: -10)
                    if let point { dots(at: point, in: size) }
                    Follower(x: x) { readout(point, at: point?.sample.date ?? pointed) }
                        .frame(width: size.width, height: 24)
                        .offset(y: -34)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .padding(Self.reach)
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active(let place):
                    let share = min(1, max(0, (place.x - Self.reach.leading) / max(1, size.width)))
                    pointed = trace.interval.start + trace.interval.duration * share
                case .ended: pointed = nil
                }
            }
            .padding(Self.reach.opposite)
        }
    }

    private func dots(at point: UsageTrace.Point, in size: CGSize) -> some View {
        ForEach(metric.lines.reversed()) { line in
            Circle()
                .fill(line.color)
                .padding(2)
                .background(Theme.block, in: .circle)
                .frame(width: 12, height: 12)
                .position(x: trace.position(of: point.sample.date) * size.width, y: (1 - line.value(point.sample) / ceiling) * size.height)
        }
    }

    private func readout(_ point: UsageTrace.Point?, at date: Date) -> some View {
        HStack(spacing: 12) {
            Text(trace.span.moment(date)).foregroundStyle(Theme.secondary)
            if let point {
                ForEach(metric.lines) { line in
                    HStack(spacing: 6) {
                        if metric.lines.count > 1 {
                            LineKey(color: line.color)
                            Text(line.name).foregroundStyle(Theme.secondary)
                        }
                        Text(metric.text(line.value(point.sample))).fontWeight(.medium).foregroundStyle(Theme.ink)
                    }
                }
            } else {
                Text("Aucune mesure").foregroundStyle(Theme.ink)
            }
        }
        .font(.small)
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Theme.controlHover, in: .rect(cornerRadius: Radius.control))
    }
}

/// Keeps what it holds centred on a point, as far as the edges allow.
private struct Follower: Layout {
    let x: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let width = subview.sizeThatFits(.unspecified).width
            let left = max(0, min(x - width / 2, bounds.width - width))
            subview.place(at: CGPoint(x: bounds.minX + left, y: bounds.minY), proposal: .unspecified)
        }
    }
}

extension EdgeInsets {
    fileprivate var opposite: EdgeInsets { EdgeInsets(top: -top, leading: -leading, bottom: -bottom, trailing: -trailing) }
}

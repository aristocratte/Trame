import SwiftUI

/// A `KeyFigure` to be set: what the machine takes of something, in a figure and on a strip, and what that leaves.
struct StockTile<Supply: Stock, Place: View>: View {
    let metric: Metric
    let stock: Supply
    @Binding var part: Supply.Part
    /// Where it is taken from, after the words that say what is left there.
    @ViewBuilder let place: Place

    var body: some View {
        TileFrame(metric: metric) {
            StockFigure(title: metric.title, stock: stock, part: $part)
            StockStrip(title: metric.title, stock: stock, color: metric.color, part: $part)
                .padding(.top, 2)
            HStack(spacing: 4) {
                if let left = stock.left(after: part) {
                    Text(stock.outlook(leaving: left))
                        .foregroundStyle(left < 0 ? Theme.warning : Theme.secondary)
                        .contentTransition(.numericText())
                        .layoutPriority(1)
                }
                place
            }
            .font(.small)
            .monospacedDigit()
            .foregroundStyle(Theme.secondary)
            .lineLimit(1)
            .padding(.top, 6)
        }
    }
}

extension StockTile where Place == EmptyView {
    init(metric: Metric, stock: Supply, part: Binding<Supply.Part>) {
        self.init(metric: metric, stock: stock, part: part) { EmptyView() }
    }
}

/// The frame of a `KeyFigure`, around something else than a button.
struct TileFrame<Content: View>: View {
    let metric: Metric
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: metric.symbol).font(.system(size: 12, weight: .medium))
                Text(metric.title).font(.label)
            }
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 12)
            .frame(height: 34)
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 12)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Theme.block, in: .rect(cornerRadius: Radius.tile))
        }
        .padding(4)
        .background(Theme.well, in: .rect(cornerRadius: Radius.block))
    }
}

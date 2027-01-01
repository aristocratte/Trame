import SwiftUI

/// Two blocks side by side, the first twice as wide as the second, which keeps enough room for its text.
struct SummaryColumns: Layout {
    /// Both get the height of the taller one.
    var isLevel = false

    private static let narrowest = 316.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 1040
        return CGSize(width: width, height: height(of: subviews, in: width))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height: CGFloat? = isLevel ? height(of: subviews, in: bounds.width) : nil
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: height))
            x += width + Spacing.block
        }
    }

    private func height(of subviews: Subviews, in width: Double) -> Double {
        zip(subviews, widths(in: width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
    }

    private func widths(in width: Double) -> [Double] {
        let second = max(Self.narrowest, ((width - Spacing.block) / 3).rounded())
        return [width - Spacing.block - second, second]
    }
}

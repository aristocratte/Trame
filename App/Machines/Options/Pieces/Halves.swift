import SwiftUI

/// Two things side by side when both have room, one under the other when they do not.
struct Halves: Layout {
    /// What one half needs at least.
    var minimum = 330.0
    var spacing = 36.0
    /// Between the two when one is under the other.
    var gap = 20.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minimum * 2 + spacing
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: share(of: width), height: nil)).height }
        let height = isSplit(width) ? heights.max() ?? 0 : heights.reduce(0, +) + gap * Double(max(0, heights.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let share = share(of: bounds.width)
        var (x, y) = (bounds.minX, bounds.minY)
        for subview in subviews {
            let half = ProposedViewSize(width: share, height: nil)
            subview.place(at: CGPoint(x: x, y: y), proposal: half)
            if isSplit(bounds.width) { x += share + spacing } else { y += subview.sizeThatFits(half).height + gap }
        }
    }

    private func isSplit(_ width: Double) -> Bool { width >= minimum * 2 + spacing }

    private func share(of width: Double) -> Double { isSplit(width) ? ((width - spacing) / 2).rounded(.down) : width }
}

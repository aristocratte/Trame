import SwiftUI

/// Cards of one width on rows of one length: six of them make one row, or two of three, never five and one.
struct EvenRows: Layout {
    /// Enough for the longest name on a card.
    var minimum = 152.0
    var maximum = 340.0
    var spacing = 10.0
    /// Makes cards as wide as those of a row of that many, so that two groups line up.
    var places: Int?

    /// The most columns that leave the fewest holes in the last row, without ever making more than twice the rows it takes.
    nonisolated static func columns(for count: Int, upTo limit: Int) -> Int {
        guard count > limit else { return max(1, count) }
        return (max(1, (limit + 1) / 2)...limit).min { left, right in
            let (holesLeft, holesRight) = ((left - count % left) % left, (right - count % right) % right)
            return (holesLeft, right) < (holesRight, left)
        } ?? limit
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minimum * Double(subviews.count) + spacing * Double(max(0, subviews.count - 1))
        let grid = grid(of: subviews, in: width)
        let height = heights(of: subviews, in: grid).reduce(0, +) + spacing * Double(max(0, grid.rows - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let grid = grid(of: subviews, in: bounds.width)
        var y = bounds.minY
        for (row, height) in heights(of: subviews, in: grid).enumerated() {
            for column in 0..<grid.columns {
                let index = row * grid.columns + column
                guard index < subviews.count else { break }
                // On whole points, so that the pictures stay sharp.
                let left = (Double(column) * (grid.width + spacing)).rounded()
                let right = (Double(column + 1) * (grid.width + spacing) - spacing).rounded()
                subviews[index].place(at: CGPoint(x: bounds.minX + left, y: y), proposal: ProposedViewSize(width: right - left, height: height))
            }
            y += height + spacing
        }
    }

    private struct Grid {
        let columns: Int
        let rows: Int
        let width: Double
    }

    private func grid(of subviews: Subviews, in width: Double) -> Grid {
        let limit = max(1, Int((width + spacing) / (minimum + spacing)))
        let columns = Self.columns(for: places ?? subviews.count, upTo: limit)
        let share = (width - spacing * Double(columns - 1)) / Double(columns)
        return Grid(columns: columns, rows: (subviews.count + columns - 1) / columns, width: min(maximum, share))
    }

    private func heights(of subviews: Subviews, in grid: Grid) -> [Double] {
        (0..<grid.rows).map { row in
            subviews[(row * grid.columns)..<min(subviews.count, (row + 1) * grid.columns)]
                .map { $0.sizeThatFits(ProposedViewSize(width: grid.width, height: nil)).height }
                .max() ?? 0
        }
    }
}

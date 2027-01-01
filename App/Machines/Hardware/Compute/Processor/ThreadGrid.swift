import CoreGraphics

/// Where each thread is drawn.
nonisolated struct ThreadGrid: Equatable, Sendable {
    let count: Int
    let columns: Int
    /// From the left of one cell to the left of the next.
    let pitch: Double

    static let cell = 32.0
    private static let gap = 6.0

    init(count: Int, width: Double) {
        self.count = count
        let most = max(1, Int((width + Self.gap) / (40 + Self.gap)))
        // Even rows: 64 threads make four rows of 16, not three of 21 and one thread.
        columns = count <= most ? count : [32, 24, 16, 12, 8, 4].first { $0 <= most && count.isMultiple(of: $0) } ?? most
        pitch = min(88, (width + Self.gap) / Double(columns))
    }

    var height: Double {
        let rows = (count + columns - 1) / columns
        return Double(rows) * (Self.cell + Self.gap) - Self.gap
    }

    func frame(of thread: Int) -> CGRect {
        CGRect(x: Double(thread % columns) * pitch, y: Double(thread / columns) * (Self.cell + Self.gap), width: pitch - Self.gap, height: Self.cell)
    }

    /// `nil` between two rows, and past the last one.
    func thread(at point: CGPoint) -> Int? {
        guard point.x >= 0, point.y >= 0 else { return nil }
        let (column, row) = (Int(point.x / pitch), Int(point.y / (Self.cell + Self.gap)))
        let thread = row * columns + column
        return column < columns && thread < count ? thread : nil
    }
}

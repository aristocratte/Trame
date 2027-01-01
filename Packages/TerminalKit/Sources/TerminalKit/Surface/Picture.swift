import CoreGraphics

/// What decides how the surface looks. From one to the next, only what differs is drawn again.
struct Picture: Equatable {
    /// A change of any of these is a change everywhere.
    struct Frame: Equatable {
        var offset: CGFloat
        var size: GridSize
        var isReversed: Bool
        /// The pointer is then an arrow.
        var isMouseTaken: Bool
    }

    struct Row: Equatable {
        var number: Int
        var stamp: Int
        var marked: Range<Int>?
        var cursor: CursorMark?
        /// What is being composed at the cursor.
        var composed: String?
    }

    var frame: Frame
    var rows: [Row]
    /// The first line there is to see, further up.
    var firstNumber: Int

    /// The lines to draw again. `nil` for everything.
    func changes(since old: Picture?) -> [Int]? {
        guard let old, old.frame == frame, old.rows.count == rows.count else { return nil }
        return zip(old.rows, rows).filter { $0 != $1 }.map(\.1.number)
    }
}

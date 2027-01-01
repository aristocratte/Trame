struct Cursor: Equatable {
    var row = 0
    /// Equal to the width once a line is full: the next letter goes to the next line, but nothing moves until it comes.
    var column = 0
}

/// What `ESC 7` keeps for `ESC 8`.
struct SavedCursor {
    var cursor = Cursor()
    var pen = Pen()
    var letters = CharacterSets()
    var usesOrigin = false
}

/// One of the two screens of a terminal: the usual one, or the one a full-screen program takes and gives back.
struct Page {
    var lines: [Line]
    var cursor = Cursor()
    var saved: SavedCursor?
    /// The rows that scroll. The others stay, like the progress bar of `apt`.
    var margins: Range<Int>

    init(_ size: GridSize, on ground: Ink = .standard) {
        lines = Array(repeating: Line(blank: size.columns, on: ground), count: size.rows)
        margins = 0..<size.rows
    }
}

/// Which parts of a picture changed, by squares of 64 pixels: a cursor that blinks is one square, whatever else moves far from it.
struct Tiles: Equatable, Sendable {
    static let side = 64

    private let width: Int
    private let height: Int
    private let columns: Int
    private var marks: [Bool]

    /// Of a picture of `width` by `height` pixels.
    init(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        columns = (width + Self.side - 1) / Self.side
        marks = Array(repeating: false, count: columns * ((height + Self.side - 1) / Self.side))
    }

    var isEmpty: Bool { !marks.contains(true) }

    mutating func insert(_ area: Area) {
        guard !area.isEmpty else { return }
        for line in area.y / Self.side...(area.y + area.height - 1) / Self.side {
            for column in area.x / Self.side...(area.x + area.width - 1) / Self.side { marks[line * columns + column] = true }
        }
    }

    mutating func formUnion(_ other: Tiles) {
        for index in marks.indices where other.marks[index] { marks[index] = true }
    }

    mutating func removeAll() {
        for index in marks.indices { marks[index] = false }
    }

    /// The parts to copy: squares that touch on a line are one piece.
    var areas: [Area] {
        stride(from: 0, to: marks.count, by: columns).flatMap { first -> [Area] in
            let y = first / columns * Self.side
            var pieces: [Area] = []
            for column in 0..<columns where marks[first + column] {
                let x = column * Self.side, right = min(x + Self.side, width)
                if let last = pieces.last, last.x + last.width == x {
                    pieces[pieces.count - 1].width = right - last.x
                } else {
                    pieces.append(Area(x: x, y: y, width: right - x, height: min(Self.side, height - y)))
                }
            }
            return pieces
        }
    }
}

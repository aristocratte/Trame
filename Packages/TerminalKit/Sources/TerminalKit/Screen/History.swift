/// What has scrolled away. It forgets its beginning rather than grow without end.
struct History {
    static let mostLines = 10_000
    /// Ten thousand lines are nothing in a window of 100 columns. In one of 1000 columns, full of emoji, they would be.
    static let mostBytes = 48 << 20

    private var lines: [Line] = []
    private var first = 0
    private var bytes = 0
    /// How many lines are gone for good. A line is numbered from the very first one, so its number never changes.
    private(set) var forgotten = 0

    var count: Int { lines.count - first }
    var all: ArraySlice<Line> { lines[first...] }
    subscript(index: Int) -> Line { lines[first + index] }

    mutating func append(_ line: Line) {
        lines.append(line)
        bytes += line.bytes
        while count > Self.mostLines || bytes > Self.mostBytes { forgetFirst() }
    }

    mutating func removeAll() {
        forgotten += count
        (lines, first, bytes) = ([], 0, 0)
    }

    mutating func replaceAll(with lines: some Sequence<Line>) {
        (self.lines, first, bytes) = ([], 0, 0)
        for line in lines { append(line) }
    }

    private mutating func forgetFirst() {
        bytes -= lines[first].bytes
        lines[first] = Line()
        first += 1
        forgotten += 1
        // Moving the rest at every line would cost more than the line itself.
        if first >= 4096 {
            lines.removeFirst(first)
            first = 0
        }
    }
}

extension Line {
    /// About what it holds in memory.
    fileprivate var bytes: Int { 96 + cells.count * MemoryLayout<Cell>.stride + clusters.count * 112 }
}

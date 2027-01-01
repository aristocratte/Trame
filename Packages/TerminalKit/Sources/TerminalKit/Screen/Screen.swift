/// Everything a terminal shows and remembers. What it does with each command is in `Sequences`.
struct Screen {
    private(set) var size: GridSize
    var page: Page
    /// The usual screen, while a program has taken the other one.
    private(set) var shelved: Page?
    var history = History()

    var pen = Pen()
    var letters = CharacterSets()
    var modes = Modes()
    var tabs: TabStops
    var title = ""
    var savedTitles: [String] = []
    /// The last letter written, that a program may ask to repeat.
    var lastLetter: Unicode.Scalar?

    /// What the app draws with. A program may ask for it, to know whether the ground is dark.
    var colors: Colors?
    /// What the terminal owes the machine, until it is sent.
    private(set) var answers: [UInt8] = []

    /// Counts the pieces of news. A line carries the number of the last one that changed it.
    private(set) var clock = 0
    /// Changes when a line number no longer means the same line: another width, another screen, everything erased.
    private(set) var epoch = 0

    init(_ size: GridSize) {
        self.size = size
        page = Page(size)
        tabs = TabStops(columns: size.columns)
    }

    var isOnOtherPage: Bool { shelved != nil }

    /// Before anything changes, so that the lines that do can say when.
    mutating func startNews() { clock += 1 }

    mutating func edit(_ row: Int, _ change: (inout Line) -> Void) {
        page.lines[row].stamp = clock
        change(&page.lines[row])
    }

    /// A machine that asks a thousand times gets a few hundred answers.
    mutating func answer(_ text: String) {
        guard answers.count < 4096 else { return }
        answers += Array(text.utf8)
    }

    mutating func takeAnswers() -> [UInt8] {
        defer { answers = [] }
        return answers
    }
}

// The two pages.
extension Screen {
    /// A blank page for a full-screen program. The usual one waits with its cursor.
    mutating func takeOtherPage() {
        guard shelved == nil else { return }
        saveCursor()
        let cursor = page.cursor
        shelved = page
        page = Page(size, on: pen.ground)
        page.cursor = cursor
        everythingMoved()
    }

    mutating func giveOtherPageBack() {
        guard let usual = shelved else { return }
        page = usual
        shelved = nil
        restoreCursor()
        page.cursor = usual.cursor
        everythingMoved()
    }

    mutating func saveCursor() {
        page.saved = SavedCursor(cursor: page.cursor, pen: pen, letters: letters, usesOrigin: modes.usesOrigin)
    }

    mutating func restoreCursor() {
        let saved = page.saved ?? SavedCursor()
        // The screen may have shrunk since.
        page.cursor = Cursor(row: min(saved.cursor.row, size.rows - 1), column: min(saved.cursor.column, size.columns))
        (pen, letters, modes.usesOrigin) = (saved.pen, saved.letters, saved.usesOrigin)
    }

    private mutating func everythingMoved() {
        epoch += 1
        for row in page.lines.indices { page.lines[row].stamp = clock }
    }
}

extension Screen {
    mutating func resize(to new: GridSize) {
        guard new != size else { return }
        startNews()
        size = new
        tabs.fit(new.columns)
        if shelved != nil {
            page.crop(to: new)
            shelved?.reflow(to: new, history: &history)
        } else {
            page.reflow(to: new, history: &history)
        }
        everythingMoved()
    }

    /// Keeps the line being typed, which the machine would not write again.
    mutating func clear() {
        startNews()
        history.removeAll()
        guard shelved == nil else { return }
        var first = page.cursor.row
        while first > 0, page.lines[first - 1].wraps { first -= 1 }
        let kept = page.lines[first...page.cursor.row]
        page.lines = kept + Array(repeating: Line(blank: size.columns), count: size.rows - kept.count)
        page.cursor.row -= first
        everythingMoved()
    }

    /// `ESC c`: as if it had just been switched on.
    mutating func reset() {
        var new = Screen(size)
        new.history = history
        new.history.removeAll()
        (new.colors, new.answers, new.clock, new.epoch) = (colors, answers, clock, epoch)
        self = new
        everythingMoved()
    }
}

// Lines by number: the first one the machine ever wrote is 0.
extension Screen {
    /// The lines there are to see. A full-screen program has no history.
    var numbers: Range<Int> {
        let page = firstNumberOfPage
        return (isOnOtherPage ? page : history.forgotten)..<page + size.rows
    }

    var firstNumberOfPage: Int { history.forgotten + history.count }
    var cursorPlace: Place { Place(line: firstNumberOfPage + page.cursor.row, column: visibleColumn) }

    /// Empty for a line that is gone.
    subscript(number: Int) -> Line {
        guard numbers.contains(number) else { return Line() }
        let row = number - firstNumberOfPage
        return row >= 0 ? page.lines[row] : history[number - history.forgotten]
    }
}

import Foundation
import Observation

/// A text terminal as xterm understands it: what a machine says goes in, what a person types comes out.
@MainActor @Observable
public final class Terminal {
    /// Bytes for the machine: what is typed, and what the terminal answers by itself.
    @ObservationIgnored public var onInput: ((Data) -> Void)?
    /// The grid follows the size of the view. Whoever listens late is told the size at once.
    @ObservationIgnored public var onResize: ((_ columns: Int, _ rows: Int) -> Void)? {
        didSet { if isFitted { onResize?(columns, rows) } }
    }
    /// Given by the program that runs, empty until then.
    public private(set) var title = ""
    public private(set) var hasSelection = false
    /// What is looked for in the text. `nil` when nothing is.
    public var search: String? {
        didSet {
            guard search != oldValue else { return }
            // As it is typed, from the end of the text each time: a longer one may be written further down.
            if search?.isEmpty == false { select(nil) }
            findNext()
            revision += 1
        }
    }
    /// Whether what is looked for is written nowhere.
    public private(set) var isSearchInVain = false

    /// Changes with anything a view shows.
    private(set) var revision = 0
    @ObservationIgnored private(set) var screen = Screen(GridSize(columns: 80, rows: 24))
    @ObservationIgnored private(set) var selection: Selection?
    /// Changes when the person types. A view then goes back to the end of the text.
    @ObservationIgnored private(set) var typings = 0
    /// Changes when something is found. A view then goes to it.
    @ObservationIgnored private(set) var findings = 0
    @ObservationIgnored private var parser = Parser()
    /// A view gave its size.
    @ObservationIgnored private var isFitted = false

    public init() {}

    public var columns: Int { screen.size.columns }
    public var rows: Int { screen.size.rows }

    public func feed(_ data: Data) {
        let epoch = screen.epoch
        screen.startNews()
        data.withUnsafeBytes { parser.read($0.bindMemory(to: UInt8.self), into: &screen) }
        // Marked lines that are gone, or that are no longer the same ones.
        if let selection, screen.epoch != epoch || selection.range.upperBound.line < screen.numbers.lowerBound { select(nil) }
        if title != screen.title { title = screen.title }
        revision += 1
        // Last, since the machine may speak again before this returns.
        let answers = screen.takeAnswers()
        if !answers.isEmpty { onInput?(Data(answers)) }
    }

    public func paste(_ text: String) { type(text.pasted(brackets: screen.modes.bracketsPaste)) }

    /// `nil` when nothing is.
    public var selectedText: String? {
        guard hasSelection, let selection else { return nil }
        return screen.text(in: selection.range)
    }

    /// Marks the next place where what is looked for is written: further up, since the last words are the ones that matter, unless told otherwise.
    public func findNext(goingDown: Bool = false) {
        guard let search, !search.isEmpty else { return isSearchInVain = false }
        let found = screen.nearest(search, to: selection.flatMap { $0.isEmpty ? nil : $0.range }, goingDown: goingDown)
        isSearchInVain = found == nil
        guard let found else { return }
        findings += 1
        select(Selection(found))
        revision += 1
    }

    /// Empties the screen and what has scrolled away, but for the line being typed. The page of a full-screen program is its own to erase.
    public func clear() {
        screen.clear()
        select(nil)
        revision += 1
    }
}

// What a view asks.
extension Terminal {
    func type(_ text: String) {
        guard !text.isEmpty else { return }
        select(nil)
        typings += 1
        revision += 1
        onInput?(Data(text.utf8))
    }

    func press(_ key: Key, _ modifiers: KeyModifiers) { type(key.words(modifiers, screen.modes)) }

    /// By the wheel: what is marked stays marked.
    func press(_ key: Key, times: Int) {
        guard times > 0 else { return }
        onInput?(Data(String(repeating: key.words([], screen.modes), count: times).utf8))
    }

    func report(_ report: MouseReport) {
        guard let words = report.words(screen.modes) else { return }
        onInput?(Data(words))
    }

    func report(focus isFocused: Bool) {
        guard screen.modes.reportsFocus else { return }
        onInput?(Data((isFocused ? "\u{1B}[I" : "\u{1B}[O").utf8))
    }

    func select(_ selection: Selection?) {
        guard selection != self.selection else { return }
        self.selection = selection
        let hasSelection = selection?.isEmpty == false
        if hasSelection != self.hasSelection { self.hasSelection = hasSelection }
        revision += 1
    }

    /// The colours a program may ask for.
    func use(_ colors: Colors) {
        guard colors != screen.colors else { return }
        screen.colors = colors
        revision += 1
    }

    /// The machine hears of it only when a letter more or less fits.
    func fit(_ size: GridSize) {
        guard !isFitted || size != screen.size else { return }
        isFitted = true
        screen.resize(to: size)
        select(nil)
        revision += 1
        onResize?(columns, rows)
    }
}

import AppKit

/// A text area, as VoiceOver knows them: what is written, where the cursor is, what is marked.
extension TerminalSurface {
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }
    override func accessibilityLabel() -> String? { "Terminal" }
    override func accessibilityChildren() -> [Any]? { nil }
    override func isAccessibilityFocused() -> Bool { focus.isHere }
    override func setAccessibilityFocused(_ isFocused: Bool) { if isFocused { window?.makeFirstResponder(self) } }

    override func accessibilityValue() -> Any? { readable.text }
    override func accessibilityNumberOfCharacters() -> Int { readable.length }
    override func accessibilityString(for range: NSRange) -> String? { readable.string(in: range) }
    override func accessibilityLine(for index: Int) -> Int { readable.line(at: index) }
    override func accessibilityRange(forLine line: Int) -> NSRange { readable.range(ofLine: line) }

    override func accessibilitySelectedText() -> String? { terminal.selectedText ?? "" }
    override func accessibilitySelectedTextRange() -> NSRange {
        let readable = readable
        guard terminal.hasSelection, let marked = terminal.selection?.range else { return NSRange(location: readable.index(of: screen.cursorPlace, in: screen), length: 0) }
        let start = readable.index(of: marked.lowerBound, in: screen)
        return NSRange(location: start, length: readable.index(of: marked.upperBound, in: screen) - start)
    }

    override func accessibilityInsertionPointLineNumber() -> Int { screen.cursorPlace.line - screen.numbers.lowerBound }

    override func accessibilityVisibleCharacterRange() -> NSRange {
        let (readable, lines) = (readable, visibleLines)
        let start = readable.index(of: Place(line: lines.lowerBound, column: 0), in: screen)
        return NSRange(location: start, length: readable.index(of: Place(line: max(lines.upperBound - 1, 0), column: screen.size.columns), in: screen) - start)
    }

    override func accessibilityFrame(for range: NSRange) -> NSRect {
        guard range.location != NSNotFound, let window else { return .zero }
        let readable = readable
        let (start, end) = (readable.place(of: range.location, in: screen), readable.place(of: NSMaxRange(range), in: screen))
        func x(_ column: Int) -> CGFloat { outfit.margin + CGFloat(column) * metrics.width }
        var frame = rectangle(ofLine: start.line).union(rectangle(ofLine: end.line))
        // On a single line, the letters themselves.
        if start.line == end.line { (frame.origin.x, frame.size.width) = (x(start.column), max(x(end.column) - x(start.column), 1)) }
        return window.convertToScreen(convert(frame, to: nil))
    }

    override func accessibilityRange(for point: NSPoint) -> NSRange {
        guard let window else { return NSRange(location: NSNotFound, length: 0) }
        let place = place(at: window.convertPoint(fromScreen: point), .words)
        return NSRange(location: readable.index(of: place, in: screen), length: 1)
    }

    /// Often enough to follow what is typed, not so often that a build log would keep VoiceOver from saying anything.
    func tellAccessibility(at now: Double) {
        guard focus.isHere, NSWorkspace.shared.isVoiceOverEnabled, terminal.revision != told.revision, now - told.time > 0.2 else { return }
        told = (terminal.revision, now)
        NSAccessibility.post(element: self, notification: .valueChanged)
        NSAccessibility.post(element: self, notification: .selectedTextChanged)
    }
}

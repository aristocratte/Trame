import AppKit

/// Letters as the system makes them of keys: any keyboard, dead keys, option, input methods, dictation, the palette of emoji.
extension TerminalSurface: @preconcurrency NSTextInputClient {
    func insertText(_ string: Any, replacementRange: NSRange) {
        composition = Composition()
        // Dictation writes line ends too.
        terminal.type(Self.text(string).pasted(brackets: false))
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        composition = Composition(text: Self.text(string), selected: selectedRange)
    }

    func unmarkText() {
        let text = composition.text
        composition = Composition()
        terminal.type(text)
    }

    /// Keys that write nothing were heard before the system had a chance to name them.
    override func doCommand(by selector: Selector) {}

    func hasMarkedText() -> Bool { !composition.isEmpty }
    func markedRange() -> NSRange { composition.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: composition.text.utf16.count) }
    func selectedRange() -> NSRange { composition.selected }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func characterIndex(for point: NSPoint) -> Int { NSNotFound }

    /// Where the list of choices opens.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        window?.convertToScreen(convert(cursorRectangle, to: nil)) ?? .zero
    }

    private static func text(_ string: Any) -> String { (string as? NSAttributedString)?.string ?? string as? String ?? "" }
}

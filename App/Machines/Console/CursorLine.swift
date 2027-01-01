/// Whether something is written where the cursor of a terminal waits: a prompt, a question.
///
/// Knows just enough of what a terminal understands to tell letters from orders.
nonisolated struct CursorLine {
    private(set) var isEmpty = true
    private var order = Order.none

    private enum Order {
        case none
        /// After `ESC`.
        case begun
        /// `ESC [ … letter`
        case control
        /// `ESC ] … BEL`, a title for example.
        case text
        /// After an `ESC` inside a text: `ESC \` ends it.
        case ending
    }

    mutating func read(_ bytes: some Sequence<UInt8>) {
        for byte in bytes { read(byte) }
    }

    private mutating func read(_ byte: UInt8) {
        switch (order, byte) {
        case (_, 0x18), (_, 0x1A): order = .none
        case (.text, 0x07): order = .none
        case (.text, 0x1B): order = .ending
        case (.text, _): break
        case (.ending, _): order = byte == UInt8(ascii: "\\") ? .none : .text
        case (_, 0x1B): order = .begun
        case (.begun, UInt8(ascii: "[")): order = .control
        case (.begun, UInt8(ascii: "]")), (.begun, UInt8(ascii: "P")), (.begun, UInt8(ascii: "_")), (.begun, UInt8(ascii: "^")): order = .text
        // Between the two: `ESC ( B` chooses letters.
        case (.begun, 0x20...0x2F): break
        case (.begun, _): order = .none
        case (.control, 0x40...0x7E):
            order = .none
            // The cursor goes somewhere else, or what was there is erased.
            if "HfJKABEFdG".utf8.contains(byte) { isEmpty = true }
        case (.control, _): break
        case (.none, 0x0A), (.none, 0x0D): isEmpty = true
        case (.none, 0x21...): isEmpty = false
        case (.none, _): break
        }
    }
}

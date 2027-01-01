/// Something being typed over a value.
///
/// Every letter counts at once, and starts again from what was there: on the way to `16`, passing by `1` loses nothing.
nonisolated struct Typing<Value: Equatable & Sendable>: Equatable, Sendable {
    private(set) var text: String
    /// What was there before.
    let origin: Value
    /// What the text makes of it, and the origin as long as it cannot be read.
    private(set) var given: Value
    private(set) var isRead = true

    /// - Parameter text: what the field holds at first, which says the same as the value.
    init(_ text: String, over value: Value) {
        (self.text, origin, given) = (text, value, value)
    }

    /// - Parameter read: what a text makes of the origin. `nil` when it makes no sense.
    mutating func type(_ text: String, read: (String, Value) -> Value?) {
        guard text != self.text else { return }
        self.text = text
        let given = read(text, origin)
        (self.given, isRead) = (given ?? origin, given != nil)
    }

    /// Neither empty nor something that can be read.
    var isRefused: Bool { !isRead && !text.isEmpty }
}

nonisolated extension Optional {
    /// What is being typed, as long as it is what is set: undone, stepped or pulled on a bar, a value takes its place back in the field.
    func still<Value>(_ value: Value) -> Wrapped? where Wrapped == Typing<Value> {
        self?.given == value ? self : nil
    }
}

extension Character {
    nonisolated var isASCIIDigit: Bool { ("0"..."9").contains(self) }
    nonisolated var isASCIIHexDigit: Bool { isASCII && isHexDigit }
}

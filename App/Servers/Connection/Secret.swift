/// Something typed that is not to be shown, logged or kept: a password, the secret of a token. Its description says nothing of it.
nonisolated struct Secret: Hashable, Sendable {
    var text = ""

    var isEmpty: Bool { text.isEmpty }
    mutating func forget() { text = "" }
}

nonisolated extension Secret: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "•••" }
    var debugDescription: String { description }
    /// `dump` looks through values without asking them.
    var customMirror: Mirror { Mirror(self, children: []) }
}

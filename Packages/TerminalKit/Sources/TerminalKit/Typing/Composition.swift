import Foundation

/// What an input method is still putting together: an accent that waits for its letter, a word of Japanese.
struct Composition: Equatable {
    var text = ""
    var selected = NSRange(location: 0, length: 0)

    var isEmpty: Bool { text.isEmpty }
}

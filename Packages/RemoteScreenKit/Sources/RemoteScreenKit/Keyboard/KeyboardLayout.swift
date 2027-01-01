import Carbon
import Foundation

/// What each key types on a keyboard that macOS knows: « French », « French – PC », « U.S. ».
struct KeyboardLayout: Sendable {
    /// A key, by its number on a Mac, and what is held with it.
    struct Touch: Hashable, Sendable {
        var key: UInt16
        var shift = false
        /// On a PC, the key on the right of the space bar: AltGr.
        var option = false
    }

    struct Letter: Hashable, Sendable {
        var character: Character
        /// An accent that waits for the letter it goes on.
        var isDead = false

        /// A sign that programs and passwords are full of, and that takes ⌥ on many keyboards of Apple. Not `ƒ` or `∞`: ⌥F is for a menu of the machine.
        var isSymbol: Bool { character == "€" || character.isASCII && !character.isLetter && !character.isNumber }

        /// The same sign, that waits for nothing.
        var standing: Letter { Letter(character: character) }
    }

    private let letters: [Touch: Letter]
    private let touches: [Letter: Touch]

    func letter(_ touch: Touch) -> Letter? { letters[touch] }

    /// The simplest way to type a character, by an accent that waits only if there is no other.
    func touch(typing letter: Letter) -> Touch? { touches[letter] ?? touches[Letter(character: letter.character, isDead: !letter.isDead)] }

    /// One key, or an accent and then a letter: `ê` is `^` and `e`. Empty when this keyboard cannot.
    func touches(typing character: Character) -> [(touch: Touch, letter: Letter)] {
        let whole = Letter(character: character), direct = touch(typing: whole)
        // What macOS has behind ⌥ is not all on a PC: only the signs that programs need are there for sure.
        if let direct, !direct.option || whole.isSymbol { return [(direct, whole)] }
        let parts = String(character).decomposedStringWithCanonicalMapping.unicodeScalars
        if parts.count == 2, let base = parts.first, let mark = parts.last, let accent = Self.accents[mark] {
            let (accent, letter) = (Letter(character: accent, isDead: true), Letter(character: Character(base)))
            if let first = touches[accent], let second = touch(typing: letter) { return [(first, accent), (second, letter)] }
        }
        return direct.map { [($0, whole)] } ?? []
    }

    private static let accents: [Unicode.Scalar: Character] = ["\u{300}": "`", "\u{301}": "´", "\u{302}": "^", "\u{303}": "~", "\u{308}": "¨", "\u{327}": "¸"]

    /// Where a key of this layout is on a PC keyboard. An American one has its accent grave where the others have a key more.
    func place(of key: UInt16) -> ScanCode? { ScanCode(macKey: key, isISO: letters[Touch(key: 50)]?.character != "`") }
}

@MainActor extension KeyboardLayout {
    /// Which one is chosen on this Mac now: `com.apple.keylayout.French`.
    static var chosen: String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(id).takeUnretainedValue() as String
    }

    /// Any layout that macOS has, shown in the menu bar of the person or not.
    init?(id: String) {
        let wanted = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let source = (TISCreateInputSourceList(wanted, true)?.takeRetainedValue() as? [TISInputSource])?.first,
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let table = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        // From the easiest to type to the hardest. The key before 1 comes last: macOS puts things on it that a PC does not have.
        let keys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24] + [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30]
            + [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39, 42] + [50, 6, 7, 8, 9, 11, 45, 46, 43, 47, 44] + [10]
        let ways = [(false, false), (true, false), (false, true), (true, true)]
        var letters: [Touch: Letter] = [:], touches: [Letter: Touch] = [:]
        for (shift, option) in ways {
            for key in keys {
                let touch = Touch(key: key, shift: shift, option: option)
                guard let letter = table.letter(of: touch) else { continue }
                letters[touch] = letter
                touches[letter] = touches[letter] ?? touch
            }
        }
        (self.letters, self.touches) = (letters, touches)
    }
}

extension Data {
    fileprivate func letter(of touch: KeyboardLayout.Touch) -> KeyboardLayout.Letter? {
        let held = UInt32((touch.shift ? shiftKey : 0) | (touch.option ? optionKey : 0)) >> 8
        func translate(_ options: Int) -> (text: String, isWaiting: Bool) {
            var waiting: UInt32 = 0, count = 0, units = [UniChar](repeating: 0, count: 4)
            withUnsafeBytes { table in
                _ = UCKeyTranslate(
                    table.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), touch.key, UInt16(kUCKeyActionDown), held, UInt32(LMGetKbdType()),
                    OptionBits(options), &waiting, units.count, &count, &units
                )
            }
            return (String(utf16CodeUnits: units, count: count), waiting != 0)
        }
        let typed = translate(0)
        let text = typed.isWaiting ? translate(kUCKeyTranslateNoDeadKeysMask).text : typed.text
        guard let character = text.first, text.count == 1, character.unicodeScalars.allSatisfy({ !$0.properties.isWhitespace && $0.value >= 32 }) else { return nil }
        return KeyboardLayout.Letter(character: character, isDead: typed.isWaiting)
    }
}

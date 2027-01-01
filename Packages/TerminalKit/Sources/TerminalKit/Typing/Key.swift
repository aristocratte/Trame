/// The keys held with another one. xterm counts them the same way: shift, option, control.
struct KeyModifiers: OptionSet {
    let rawValue: Int

    static let shift = KeyModifiers(rawValue: 1)
    static let option = KeyModifiers(rawValue: 2)
    static let control = KeyModifiers(rawValue: 4)
}

/// A key that does something rather than write a letter.
enum Key: Equatable {
    case up, down, right, left, home, end
    case insert, delete, pageUp, pageDown
    case backspace, tab, enter, escape
    case function(Int)
    /// A key of the keypad, by what is printed on it. Return is `\r`.
    case keypad(Character)

    /// What the program hears.
    func words(_ modifiers: KeyModifiers = [], _ modes: Modes = Modes()) -> String {
        switch self {
        case .up: arrow("A", modifiers, modes)
        case .down: arrow("B", modifiers, modes)
        // By words, as everywhere on a Mac: what `bash` and `zsh` expect from option.
        case .right: modifiers == .option ? "\u{1B}f" : arrow("C", modifiers, modes)
        case .left: modifiers == .option ? "\u{1B}b" : arrow("D", modifiers, modes)
        case .home: arrow("H", modifiers, modes)
        case .end: arrow("F", modifiers, modes)
        case .insert: numbered(2, modifiers)
        case .delete: modifiers == .option ? "\u{1B}d" : numbered(3, modifiers)
        case .pageUp: numbered(5, modifiers)
        case .pageDown: numbered(6, modifiers)
        case .backspace: (modifiers.contains(.option) ? "\u{1B}" : "") + (modifiers.contains(.control) ? "\u{08}" : "\u{7F}")
        case .tab: modifiers.contains(.shift) ? "\u{1B}[Z" : "\t"
        case .enter: (modifiers.contains(.option) ? "\u{1B}" : "") + (modes.linefeedReturns ? "\r\n" : "\r")
        case .escape: modifiers.contains(.option) ? "\u{1B}\u{1B}" : "\u{1B}"
        case .function(let number): function(number, modifiers)
        case .keypad(let printed): keypad(printed, modifiers, modes)
        }
    }

    private func arrow(_ letter: Character, _ modifiers: KeyModifiers, _ modes: Modes) -> String {
        if !modifiers.isEmpty { return "\u{1B}[1;\(modifiers.rawValue + 1)\(letter)" }
        return (modes.applicationCursorKeys ? "\u{1B}O" : "\u{1B}[") + String(letter)
    }

    private func numbered(_ number: Int, _ modifiers: KeyModifiers) -> String {
        modifiers.isEmpty ? "\u{1B}[\(number)~" : "\u{1B}[\(number);\(modifiers.rawValue + 1)~"
    }

    /// F13 and the next ones are F1 and the next ones with shift, for terminfo.
    private func function(_ number: Int, _ modifiers: KeyModifiers) -> String {
        switch number {
        case 1...4:
            let letter = ["P", "Q", "R", "S"][number - 1]
            return modifiers.isEmpty ? "\u{1B}O\(letter)" : "\u{1B}[1;\(modifiers.rawValue + 1)\(letter)"
        case 5...12: return numbered([15, 17, 18, 19, 20, 21, 23, 24][number - 5], modifiers)
        case 13...24: return function(number - 12, modifiers.union(.shift))
        default: return ""
        }
    }

    /// A Mac has no Num Lock: digits are digits, as on a PC where it is lit. Shift puts it out for one key there, and does here:
    /// a program that asked for the keys themselves then hears of them.
    private func keypad(_ printed: Character, _ modifiers: KeyModifiers, _ modes: Modes) -> String {
        guard modes.applicationKeypad, modifiers.contains(.shift), let place = Array("0123456789*+,-./=\r").firstIndex(of: printed) else {
            return printed == "\r" ? Key.enter.words(modifiers, modes) : String(printed)
        }
        return "\u{1B}O\(Array("pqrstuvwxyjklmnoXM")[place])"
    }
}

extension Unicode.Scalar {
    /// What control makes of a letter: 3 for C.
    var withControl: Unicode.Scalar? {
        switch self {
        case "a"..."z", "A"..."Z": Unicode.Scalar(UInt8(value & 0x1F))
        case " ", "@", "2": "\0"
        case "[", "3": "\u{1B}"
        case "\\", "4": "\u{1C}"
        case "]", "5": "\u{1D}"
        case "^", "6": "\u{1E}"
        case "_", "-", "/", "7": "\u{1F}"
        case "?", "8": "\u{7F}"
        default: nil
        }
    }
}

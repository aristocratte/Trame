/// `CSI ? 25 h`: numbers, and the letters around them that tell one command from another.
struct Command {
    /// `?`, `>`, `<` or `=`. Zero without.
    var prefix: UInt8 = 0
    /// What stands before the last letter, like the space of `CSI 5 SP q`. Zero without.
    var intermediate: UInt8 = 0
    var parameters = Parameters()

    mutating func removeAll() {
        (prefix, intermediate) = (0, 0)
        parameters.removeAll()
    }
}

// Which command does what. An unknown one does nothing.
extension Screen {
    /// The bytes below 32, wherever they stand.
    mutating func control(_ byte: UInt8) {
        switch byte {
        case 0x08: move(columns: -1)
        case 0x09: tab(1)
        case 0x0A, 0x0B, 0x0C: feedLine()
        case 0x0D: page.cursor.column = 0
        case 0x0E: letters.use(1)
        case 0x0F: letters.use(0)
        default: break
        }
    }

    /// `ESC 7`, or `ESC ( 0` with something between the two.
    mutating func escape(_ intermediate: UInt8, _ final: UInt8) {
        switch (Unicode.Scalar(intermediate), Unicode.Scalar(final)) {
        case ("(", _): letters.prepare(0, with: final)
        case (")", _): letters.prepare(1, with: final)
        case ("*", _): letters.prepare(2, with: final)
        case ("+", _): letters.prepare(3, with: final)
        case ("\0", "7"): saveCursor()
        case ("\0", "8"): restoreCursor()
        case ("\0", "="): modes.applicationKeypad = true
        case ("\0", ">"): modes.applicationKeypad = false
        case ("\0", "D"): index()
        case ("\0", "E"):
            page.cursor.column = 0
            index()
        case ("\0", "H"): tabs[visibleColumn] = true
        case ("\0", "M"): reverseIndex()
        case ("\0", "N"): letters.useOnce(2)
        case ("\0", "O"): letters.useOnce(3)
        case ("\0", "Z"): introduce()
        case ("\0", "c"): reset()
        case ("\0", "n"): letters.use(2)
        case ("\0", "o"): letters.use(3)
        case ("#", "8"): fillWithE()
        default: break
        }
    }

    mutating func perform(_ command: Command, _ final: UInt8) {
        switch (command.prefix, command.intermediate) {
        case (0, 0): perform(Unicode.Scalar(final), command.parameters)
        case (UInt8(ascii: "?"), 0): performPrivate(Unicode.Scalar(final), command.parameters)
        case (UInt8(ascii: ">"), 0): if final == UInt8(ascii: "c") { tellVersion() }
        case (0, UInt8(ascii: " ")): if final == UInt8(ascii: "q") { setCursorShape(command.parameters[0] ?? 0) }
        case (0, UInt8(ascii: "!")): if final == UInt8(ascii: "p") { resetGently() }
        case (UInt8(ascii: "?"), UInt8(ascii: "$")): if final == UInt8(ascii: "p") { tellPrivateMode(command.parameters[0] ?? 0) }
        default: break
        }
    }

    private mutating func perform(_ final: Unicode.Scalar, _ parameters: Parameters) {
        switch final {
        case "m": setPen(parameters)
        case "H", "f": move(toRow: parameters.times(0) - 1, column: parameters.times(1) - 1)
        case "K": eraseLine(parameters[0] ?? 0)
        case "J": eraseScreen(parameters[0] ?? 0)
        case "A": move(rows: -parameters.times())
        case "B", "e": move(rows: parameters.times())
        case "C", "a": move(columns: parameters.times())
        case "D": move(columns: -parameters.times())
        case "E":
            move(rows: parameters.times())
            page.cursor.column = 0
        case "F":
            move(rows: -parameters.times())
            page.cursor.column = 0
        case "G", "`": move(toColumn: parameters.times() - 1)
        case "d": move(toRow: parameters.times() - 1)
        case "I": tab(parameters.times())
        case "Z": tabBack(parameters.times())
        case "@": insertBlanks(parameters.times())
        case "P": removeLetters(parameters.times())
        case "X": eraseLetters(parameters.times())
        case "L": insertLines(parameters.times())
        case "M": removeLines(parameters.times())
        case "S": scrollUp(parameters.times(), in: page.margins, keepsHistory: true)
        // With more numbers it is about the mouse.
        case "T" where parameters.count <= 1: scrollDown(parameters.times(), in: page.margins)
        case "b": repeatLastLetter(parameters.times())
        case "r": setMargins(first: parameters.times(0), last: parameters[1].flatMap { $0 > 0 ? $0 : nil } ?? size.rows)
        case "h": setModes(parameters, isPrivate: false, to: true)
        case "l": setModes(parameters, isPrivate: false, to: false)
        case "g": removeTabs(parameters[0] ?? 0)
        case "c" where parameters[0] ?? 0 == 0: introduce()
        case "n": tellState(parameters[0] ?? 0)
        case "s" where parameters.count == 0: saveCursor()
        case "u" where parameters.count == 0: restoreCursor()
        case "t": manageTitles(parameters)
        default: break
        }
    }

    private mutating func performPrivate(_ final: Unicode.Scalar, _ parameters: Parameters) {
        switch final {
        case "h": setModes(parameters, isPrivate: true, to: true)
        case "l": setModes(parameters, isPrivate: true, to: false)
        case "J": eraseScreen(parameters[0] ?? 0)
        case "K": eraseLine(parameters[0] ?? 0)
        case "n": if parameters[0] == 6 { tellPlace(prefix: "?") }
        default: break
        }
    }

    private mutating func feedLine() {
        page.lines[page.cursor.row].wraps = false
        page.cursor.column = modes.linefeedReturns ? 0 : visibleColumn
        index()
    }

    private mutating func removeTabs(_ which: Int) {
        switch which {
        case 0: tabs[visibleColumn] = false
        case 3: tabs.removeAll()
        default: break
        }
    }
}

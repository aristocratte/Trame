/// Tells text from commands in what a machine sends, in any number of pieces: the state holds in the parser, never in the piece.
///
/// It follows the state machine of DEC's terminals, as Paul Williams drew it.
struct Parser {
    private enum State {
        case text
        /// After `ESC`, then after the `(` of `ESC ( 0`, then among more of them than any command has.
        case escape, escapeIntermediate, escapeIgnored
        /// After `ESC [`, in the same way.
        case parameters, intermediate, ignored
        /// After `ESC ]`.
        case systemCommand
        /// After `ESC ] P`, that only the console of Linux knows: seven digits, and nothing to say it is over.
        case linuxColor(Int)
        /// Pictures, settings, messages for `tmux`: read to their end and dropped.
        case dropped
    }

    /// Longer than any title. The rest of a command that never ends is read, not kept.
    private static let longestSystemCommand = 4096

    private var state = State.text
    private var decoder = UTF8Decoder()
    private var command = Command()
    private var systemCommand: [UInt8] = []
    /// The byte before this one, in a command that holds a text.
    private var previous: UInt8 = 0

    mutating func read(_ bytes: UnsafeBufferPointer<UInt8>, into screen: inout Screen) {
        var index = 0
        while index < bytes.count {
            if case .text = state, !decoder.isInTheMiddle {
                let start = index
                while index < bytes.count, bytes[index] &- 0x20 < 0x5F { index += 1 }
                if index > start {
                    screen.write(ascii: UnsafeBufferPointer(rebasing: bytes[start..<index]))
                    continue
                }
            }
            read(bytes[index], into: &screen)
            index += 1
        }
    }

    private mutating func read(_ byte: UInt8, into screen: inout Screen) {
        switch byte {
        case 0x1B:
            closeText(&screen)
            closeSystemCommand(&screen, end: "\u{1B}\\")
            state = .escape
            command.removeAll()
        // CAN and SUB: forget it.
        case 0x18, 0x1A:
            closeText(&screen)
            state = .text
        default:
            switch state {
            case .text: readText(byte, &screen)
            case .systemCommand: readSystemCommand(byte, &screen)
            case .dropped: readDropped(byte)
            case .linuxColor(let missing): state = missing > 1 ? .linuxColor(missing - 1) : .text
            // A command that goes wrong with a letter in the middle of it: the letter is text.
            case _ where byte >= 0x80:
                state = .text
                readText(byte, &screen)
            // What moves the cursor works inside a command too.
            case _ where byte < 0x20: screen.control(byte)
            case _ where byte == 0x7F: break
            case .escape, .escapeIntermediate, .escapeIgnored: readEscape(byte, &screen)
            case .parameters, .intermediate, .ignored: readCommand(byte, &screen)
            }
        }
    }
}

// Text.
extension Parser {
    private mutating func readText(_ byte: UInt8, _ screen: inout Screen) {
        switch decoder.add(byte) {
        case .incomplete: break
        case .letter(let letter): write(letter, &screen)
        case .broken: screen.write("\u{FFFD}")
        case .brokenBefore:
            screen.write("\u{FFFD}")
            readText(byte, &screen)
        }
    }

    private mutating func write(_ letter: Unicode.Scalar, _ screen: inout Screen) {
        switch letter.value {
        case 0x00..<0x20: screen.control(UInt8(letter.value))
        case 0x7F: break
        // The other way to write `ESC` and a letter, in one.
        case 0x80..<0xA0:
            state = .escape
            command.removeAll()
            readEscape(UInt8(letter.value - 0x40), &screen)
        default: screen.write(letter)
        }
    }

    /// A letter cut short by a command.
    private mutating func closeText(_ screen: inout Screen) {
        guard decoder.isInTheMiddle else { return }
        decoder.removeAll()
        screen.write("\u{FFFD}")
    }
}

// Commands.
extension Parser {
    private mutating func readEscape(_ byte: UInt8, _ screen: inout Screen) {
        switch (state, byte) {
        case (.escape, UInt8(ascii: "[")): state = .parameters
        case (.escape, UInt8(ascii: "]")):
            state = .systemCommand
            systemCommand.removeAll(keepingCapacity: true)
            previous = 0
        case (.escape, UInt8(ascii: "P")), (.escape, UInt8(ascii: "X")), (.escape, UInt8(ascii: "^")), (.escape, UInt8(ascii: "_")):
            state = .dropped
            previous = 0
        case (.escape, 0x20...0x2F):
            command.intermediate = byte
            state = .escapeIntermediate
        case (_, 0x20...0x2F): state = .escapeIgnored
        default:
            if case .escapeIgnored = state {} else { screen.escape(command.intermediate, byte) }
            state = .text
        }
    }

    private mutating func readCommand(_ byte: UInt8, _ screen: inout Screen) {
        switch (state, byte) {
        case (.parameters, 0x30...0x39): command.parameters.add(digit: byte - 0x30)
        case (.parameters, 0x3A...0x3B): command.parameters.startNext(isJoined: byte == 0x3A)
        case (.parameters, 0x3C...0x3F) where command.prefix == 0 && command.parameters.count == 0: command.prefix = byte
        case (.parameters, 0x20...0x2F):
            command.intermediate = byte
            state = .intermediate
        case (_, 0x20...0x3F): state = .ignored
        default:
            if case .ignored = state {} else { screen.perform(command, byte) }
            state = .text
        }
    }
}

// Commands that hold a text.
extension Parser {
    private mutating func readSystemCommand(_ byte: UInt8, _ screen: inout Screen) {
        defer { previous = byte }
        switch byte {
        case 0x07: closeSystemCommand(&screen, end: "\u{07}")
        case 0x00..<0x20: break
        // Two commands of the console of Linux, that say nothing when they are over. `reset` sends the first one in every container.
        case UInt8(ascii: "R") where systemCommand.isEmpty: state = .text
        case UInt8(ascii: "P") where systemCommand.isEmpty: state = .linuxColor(7)
        // U+009C, the other way to write `ESC \`.
        case 0x9C where previous == 0xC2:
            systemCommand.removeLast()
            closeSystemCommand(&screen, end: "\u{1B}\\")
        default: if systemCommand.count < Self.longestSystemCommand { systemCommand.append(byte) }
        }
    }

    private mutating func closeSystemCommand(_ screen: inout Screen, end: String) {
        guard case .systemCommand = state else { return }
        state = .text
        screen.perform(systemCommand: systemCommand, end: end)
    }

    private mutating func readDropped(_ byte: UInt8) {
        if byte == 0x9C, previous == 0xC2 { state = .text }
        previous = byte
    }
}

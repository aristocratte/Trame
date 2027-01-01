import Foundation

// `ESC ]`: the title, and the colours a program asks for before it chooses its own.
//
// The rest is left out on purpose: 52 reads and writes the clipboard, 8 opens links, 4, 10 and 11 would repaint the app.
extension Screen {
    /// - Parameter end: what closed the command. The answer ends the same way.
    mutating func perform(systemCommand bytes: [UInt8], end: String) {
        let parts = bytes.split(separator: UInt8(ascii: ";"), maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return }
        switch String(decoding: parts[0], as: UTF8.self) {
        case "0", "2": title = Self.readable(parts[1])
        case "10": tellColor(10, \.text, parts[1], end)
        case "11": tellColor(11, \.background, parts[1], end)
        case "12": tellColor(12, \.cursor, parts[1], end)
        default: break
        }
    }

    /// `CSI 22 t` and `CSI 23 t`: vim puts back the title it found. Every other `CSI t` is about the window, which belongs to the person.
    mutating func manageTitles(_ parameters: Parameters) {
        guard parameters[1] ?? 0 != 1 else { return }
        switch parameters[0] {
        case 22: if savedTitles.count < 10 { savedTitles.append(title) }
        case 23: if let saved = savedTitles.popLast() { title = saved }
        default: break
        }
    }

    private mutating func tellColor(_ number: Int, _ which: KeyPath<Colors, RGB>, _ question: ArraySlice<UInt8>, _ end: String) {
        guard Array(question) == [UInt8(ascii: "?")], let color = colors?[keyPath: which] else { return }
        let parts = [color.red, color.green, color.blue].map { String(format: "%02x%02x", $0, $0) }
        answer("\u{1B}]\(number);rgb:\(parts.joined(separator: "/"))\(end)")
    }

    /// The app shows it among its own words: one line, not too long, and nothing that turns the words around it.
    private static func readable(_ bytes: ArraySlice<UInt8>) -> String {
        let letters = String(decoding: bytes, as: UTF8.self).unicodeScalars.filter {
            switch $0.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: false
            default: true
            }
        }
        return String(String.UnicodeScalarView(letters.prefix(200)))
    }
}

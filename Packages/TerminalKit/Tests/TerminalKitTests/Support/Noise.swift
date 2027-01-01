@testable import TerminalKit

/// What a broken or a wicked machine could send: the same for the same seed.
struct Noise: RandomNumberGenerator {
    private var state: UInt64

    init(_ seed: Int) { state = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ value >> 30) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ value >> 27) &* 0x94D0_49BB_1331_11EB
        return value ^ value >> 31
    }

    mutating func number(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &self) }

    private static let letters = Array("abc xyz_#~`qéñ漢字한👍🏽👩\u{200D}💻🇫🇷e\u{301}\u{302}\u{FE0F}\u{202E}─│█░\u{85}\u{9B}\u{9D}\u{90}".unicodeScalars)
    private static let finals = Array("@ABCDEFGHIJKLMPSTXZ`abcdefghlmnpqrstuxyz{|}~".unicodeScalars)

    /// Bytes at random, or something that looks like what a program says.
    mutating func words() -> [UInt8] {
        switch number(0...11) {
        case 0: return (0..<number(1...40)).map { _ in UInt8.random(in: 0...255, using: &self) }
        case 1...4: return Array(String(String.UnicodeScalarView((0..<number(1...60)).map { _ in Self.letters.randomElement(using: &self)! })).utf8)
        case 5: return Array(["\r\n", "\n", "\r", "\u{08}", "\t", "\u{0E}", "\u{0F}", "\u{1B}", "\u{18}"].randomElement(using: &self)!.utf8)
        case 6: return Array("\u{1B}\(["7", "8", "c", "D", "E", "H", "M", "N", "O", "n", "o", "(0", "(B", ")0", "#8", "=", ">", "P", "]", "_", "^", "X", "]R", "]P"].randomElement(using: &self)!)".utf8)
        case 7: return Array("\u{1B}[?\([1, 3, 5, 6, 7, 25, 47, 66, 1000, 1002, 1003, 1004, 1006, 1047, 1048, 1049, 2004, 2026].randomElement(using: &self)!)\(["h", "l", "$p"].randomElement(using: &self)!)".utf8)
        case 8: return Array("\u{1B}]\(number(0...60));\(["?", "titre", "\u{1B}", ""].randomElement(using: &self)!)\(["\u{07}", "\u{1B}\\", ""].randomElement(using: &self)!)".utf8)
        default:
            let numbers = (0..<number(0...4)).map { _ in ["", "0", "1", "2", "3", "5", "9", "38", "48", "300", "99999999999"].randomElement(using: &self)! }
            let final = Self.finals.randomElement(using: &self)!
            return Array("\u{1B}[\(["", "", "", "", "?", ">", "="].randomElement(using: &self)!)\(numbers.joined(separator: [";", ";", ":"].randomElement(using: &self)!))\(["", "", "", " ", "$", "!"].randomElement(using: &self)!)\(final)".utf8)
        }
    }
}

extension Screen {
    /// What has to be true whatever was said. Empty when it is.
    var damage: [String] {
        var damage: [String] = []
        for page in [page, shelved].compactMap({ $0 }) {
            if page.lines.count != size.rows { damage.append("\(page.lines.count) rows") }
            if !(0..<size.rows ~= page.cursor.row && 0...size.columns ~= page.cursor.column) { damage.append("cursor \(page.cursor)") }
            if page.margins.isEmpty || page.margins.lowerBound < 0 || page.margins.upperBound > size.rows { damage.append("margins \(page.margins)") }
            for line in page.lines {
                if line.cells.count != size.columns { damage.append("\(line.cells.count) columns") }
                damage += line.damage
            }
        }
        for line in history.all { damage += line.damage }
        if history.count > History.mostLines { damage.append("\(history.count) lines of history") }
        if savedTitles.count > 10 || title.unicodeScalars.count > 200 { damage.append("titles") }
        return damage
    }
}

extension Line {
    var damage: [String] {
        var damage: [String] = []
        for (column, cell) in cells.enumerated() {
            switch cell.content {
            case .cluster(let index): if index >= clusters.count { damage.append("cluster \(index) of \(clusters.count)") }
            case .rest:
                if column == 0 { damage.append("half a letter at the start") }
                else if case .rest = cells[column - 1].content { damage.append("half a letter alone") }
                else if case .blank = cells[column - 1].content { damage.append("half a letter after nothing") }
            case .blank: if cell != Cell(blankOn: cell.pen.ground) { damage.append("a blank that is written") }
            case .letter: break
            }
        }
        if clusters.count > 2 * max(cells.count, 1) + 1 { damage.append("\(clusters.count) clusters in \(cells.count) columns") }
        if cells[used...].contains(where: { !$0.isBare }) { damage.append("letters beyond the end") }
        return damage
    }
}

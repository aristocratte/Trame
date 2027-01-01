import Foundation
@testable import TerminalKit

/// A screen of a few letters, and a machine that talks to it.
struct Bench {
    private(set) var screen: Screen
    private var parser = Parser()

    init(_ columns: Int = 10, _ rows: Int = 4, _ words: String...) {
        screen = Screen(GridSize(columns: columns, rows: rows))
        for words in words { say(words) }
    }

    mutating func say(_ words: String) { say(Array(words.utf8)) }

    mutating func say(_ bytes: [UInt8]) {
        screen.startNews()
        bytes.withUnsafeBufferPointer { parser.read($0, into: &screen) }
    }

    mutating func resize(_ columns: Int, _ rows: Int) { screen.resize(to: GridSize(columns: columns, rows: rows)) }
    mutating func change(_ change: (inout Screen) -> Void) { change(&screen) }
    mutating func answers() -> String { String(decoding: screen.takeAnswers(), as: UTF8.self) }

    /// What is on the screen, without the empty end of each row.
    var rows: [String] { screen.page.lines.map(\.trimmedText) }
    var history: [String] { screen.history.all.map(\.trimmedText) }
    /// Row, then column, from 0.
    var cursor: [Int] { [screen.page.cursor.row, screen.visibleColumn] }

    func pen(_ row: Int, _ column: Int) -> Pen { screen.page.lines[row].cells[column].pen }
}

extension Line {
    var trimmedText: String { text(in: 0..<used) }
}

/// `ESC [`
let csi = "\u{1B}["
let esc = "\u{1B}"

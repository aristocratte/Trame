import Foundation
import Testing
@testable import TerminalKit

/// Real programs in a window of 100 columns and 30 rows, recorded with `TERM=xterm-256color`: what they sent, and the screen that `tmux` made of it.
struct TapeTests {
    @Test(arguments: ["vim", "less", "curses"])
    func `a real program draws its screen`(program: String) throws {
        let tapes = try #require(Bundle.module.url(forResource: "Tapes", withExtension: nil))
        var bench = Bench(100, 30)
        bench.say(Array(try Data(contentsOf: tapes.appending(path: "\(program).bin"))))
        let expected = try String(contentsOf: tapes.appending(path: "\(program).txt"), encoding: .utf8).components(separatedBy: "\n").prefix(30)
        for (row, words) in expected.enumerated() {
            #expect(bench.rows[row].replacing(#/ +$/#, with: "") == words, "row \(row + 1)")
        }
    }
}

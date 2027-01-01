import Foundation
import Testing
@testable import TerminalKit

@MainActor
struct TerminalTests {
    private let terminal = Terminal()
    private let heard = Heard()

    private final class Heard {
        var words = ""
        var sizes: [[Int]] = []
    }

    init() {
        terminal.onInput = { [heard] in heard.words += String(decoding: $0, as: UTF8.self) }
        terminal.onResize = { [heard] in heard.sizes.append([$0, $1]) }
    }

    private func say(_ words: String) { terminal.feed(Data(words.utf8)) }

    @Test func `the machine hears what is typed, and its answers`() {
        say("\(csi)6n")
        terminal.type("ls é")
        terminal.press(.enter, [])
        #expect(heard.words == "\(csi)1;1Rls é\r")
    }

    @Test func `a pasted text is told apart when the program asks`() {
        terminal.paste("ls\nps")
        say("\(csi)?2004h")
        terminal.paste("ls\nps")
        #expect(heard.words == "ls\rps\(csi)200~ls\rps\(csi)201~")
    }

    @Test func `the size is told once, then when a letter more or less fits`() {
        #expect(heard.sizes.isEmpty)
        for _ in 0..<3 { terminal.fit(GridSize(columns: 80, rows: 24)) }
        terminal.fit(GridSize(columns: 81, rows: 24))
        terminal.fit(GridSize(columns: 81, rows: 24))
        #expect(heard.sizes == [[80, 24], [81, 24]])
        // Whoever comes late learns it too.
        var late: [Int] = []
        terminal.onResize = { late = [$0, $1] }
        #expect(late == [81, 24])
    }

    @Test func `the title of the program`() {
        say("\(esc)]0;root@pve: ~\u{07}")
        #expect(terminal.title == "root@pve: ~")
    }

    @Test func `focus is told to who asks`() {
        terminal.report(focus: true)
        say("\(csi)?1004h")
        terminal.report(focus: true)
        terminal.report(focus: false)
        #expect(heard.words == "\(csi)I\(csi)O")
    }

    @Test func `what is marked can be copied until it means something else`() {
        #expect(terminal.selectedText == nil)
        say("one two")
        let word = Selection(from: Place(line: 0, column: 5), by: .words, in: terminal.screen)
        terminal.select(word)
        #expect(terminal.hasSelection)
        #expect(terminal.selectedText == "two")
        say("\r\nthree")
        #expect(terminal.selectedText == "two")

        for change in [{ self.terminal.type("x") }, { self.say("\(csi)?1049h\(csi)?1049l") }, { self.terminal.clear() }, { self.terminal.fit(GridSize(columns: 40, rows: 10)) }] {
            terminal.select(word)
            #expect(terminal.hasSelection)
            change()
            #expect(!terminal.hasSelection)
            #expect(terminal.selectedText == nil)
        }
    }

    @Test func `marked lines that are forgotten are no longer marked`() {
        say("one")
        terminal.select(Selection(from: Place(line: 0, column: 0), by: .lines, in: terminal.screen))
        say(String(repeating: "\r\n", count: History.mostLines + 100))
        #expect(!terminal.hasSelection)
    }

    @Test func `a machine may speak while it is answered`() {
        var isFirst = true
        terminal.onInput = { [terminal] _ in
            guard isFirst else { return }
            isFirst = false
            terminal.feed(Data("again".utf8))
        }
        say("\(csi)5nonce ")
        #expect(terminal.screen.page.lines[0].trimmedText == "once again")
    }
}

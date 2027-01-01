import Foundation
import Testing
@testable import TerminalKit

@MainActor struct SearchTests {
    private func terminal(_ text: String, columns: Int = 20) -> Terminal {
        let terminal = Terminal()
        terminal.fit(GridSize(columns: columns, rows: 4))
        terminal.feed(Data(text.replacing("\n", with: "\r\n").utf8))
        return terminal
    }

    @Test func `what was written last is found first, then what is above, then round again`() {
        let terminal = terminal("Error one\nfine\nerror two\nfine\nERROR three\nfine")
        terminal.search = "error"
        #expect(terminal.selectedText == "ERROR" && !terminal.isSearchInVain)
        let first = terminal.selection
        terminal.findNext()
        terminal.findNext()
        #expect(terminal.selectedText == "Error")
        terminal.findNext()
        #expect(terminal.selection == first)
        terminal.findNext(goingDown: true)
        #expect(terminal.selectedText == "Error")
    }

    @Test func `a word that the edge of the screen has cut is found whole`() {
        let terminal = terminal("0123456789abcdef Demarrage termine", columns: 20)
        terminal.search = "démarrage"
        #expect(terminal.selectedText == "Demarrage")
        #expect(terminal.selection?.range == Place(line: 0, column: 17)..<Place(line: 1, column: 6))
    }

    @Test func `several on one line are seen one after the other`() {
        let terminal = terminal("ab ab ab")
        terminal.search = "ab"
        var columns: [Int] = []
        for _ in 0..<4 {
            columns.append(terminal.selection?.range.lowerBound.column ?? -1)
            terminal.findNext()
        }
        #expect(columns == [6, 3, 0, 6])
    }

    @Test func `what is nowhere is said, and leaves nothing marked`() {
        let terminal = terminal("fine")
        terminal.search = "lost"
        #expect(terminal.isSearchInVain && !terminal.hasSelection)
        terminal.search = nil
        #expect(!terminal.isSearchInVain)
    }

    @Test func `only a page of the web can be opened`() {
        let terminal = terminal("voir https://pve.proxmox.com/wiki/Main_Page, ou root@pam ou file:///etc/passwd", columns: 30)
        #expect(terminal.screen.link(at: Place(line: 0, column: 8))?.absoluteString == "https://pve.proxmox.com/wiki/Main_Page")
        #expect(terminal.screen.link(at: Place(line: 1, column: 3))?.absoluteString == "https://pve.proxmox.com/wiki/Main_Page")
        #expect(terminal.screen.link(at: Place(line: 0, column: 1)) == nil)
        #expect((1..<3).allSatisfy { line in (18..<30).allSatisfy { terminal.screen.link(at: Place(line: line, column: $0)) == nil } })
    }
}

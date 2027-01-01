import Testing
@testable import TerminalKit

struct HistoryTests {
    @Test func `what leaves by the top can be read again`() {
        let bench = Bench(5, 2, "1\r\n2\r\n3\r\n4")
        #expect(bench.history == ["1", "2"])
        #expect(bench.screen.numbers == 0..<4)
        #expect(bench.screen[1].trimmedText == "2")
        #expect(bench.screen[3].trimmedText == "4")
        #expect(bench.screen[99].cells.isEmpty)
    }

    /// `apt` keeps its progress bar on the last row, and lets the rest scroll above it.
    @Test func `a status line at the bottom does not stop it`() {
        let bench = Bench(8, 3, "\(csi)3;1Hbar\(csi)1;2r1\r\n2\r\n3\r\n4")
        #expect(bench.rows == ["3", "4", "bar"])
        #expect(bench.history == ["1", "2"])
    }

    @Test func `what scrolls inside a program is not kept`() {
        #expect(Bench(5, 3, "\(csi)2;3r\(csi)3H1\r\n2\r\n3\r\n4").history.isEmpty)
        #expect(Bench(5, 2, "\(csi)?1049h1\r\n2\r\n3\r\n4").history.isEmpty)
        #expect(Bench(5, 2, "1\r\n2\(csi)H\(csi)M").history.isEmpty)
    }

    @Test func `it forgets its beginning`() {
        var bench = Bench(20, 2)
        bench.say((1...30_000).map(String.init).joined(separator: "\r\n"))
        #expect(bench.screen.history.count == History.mostLines)
        #expect(bench.history.last == "29998")
        #expect(bench.history.first == "19999")
        #expect(bench.screen.numbers == 19_998..<30_000)
        #expect(bench.screen[29_999].trimmedText == "30000")
    }

    @Test func `heavy lines are forgotten sooner`() {
        var bench = Bench(1000, 2)
        let line = String(repeating: "👩🏽\u{200D}\u{200D}\u{200D}\u{200D}\u{200D}\u{200D}\u{200D}", count: 250)
        for _ in 0..<1500 { bench.say(line + "\r\n") }
        #expect(bench.screen.history.count < 1000)
        #expect(bench.screen.history.count > 100)
    }
}

struct ReflowTests {
    @Test func `lines cut by the edge are joined and cut again`() {
        var bench = Bench(6, 4, "abcdefghi\r\n12\r\n$ ")
        #expect(bench.rows == ["abcdef", "ghi", "12", "$ "])
        bench.resize(9, 4)
        #expect(bench.rows == ["abcdefghi", "12", "$ ", ""])
        #expect(bench.cursor == [2, 2])
        bench.resize(3, 4)
        #expect(bench.history == ["abc"])
        #expect(bench.rows == ["def", "ghi", "12", "$ "])
        #expect(bench.cursor == [3, 2])
        bench.resize(6, 4)
        #expect(bench.rows == ["abcdef", "ghi", "12", "$ "])
        #expect(bench.history.isEmpty)
    }

    @Test func `spaces that were typed are kept, room that was not is not`() {
        var bench = Bench(4, 3, "ab  cd\r\n$")
        bench.resize(8, 3)
        #expect(bench.rows == ["ab  cd", "$", ""])
        bench = Bench(5, 3, "abcd漢字\r\n$")
        #expect(bench.rows == ["abcd", "漢字", "$"])
        bench.resize(9, 3)
        #expect(bench.rows == ["abcd漢字", "$", ""])
        bench.resize(5, 3)
        #expect(bench.rows == ["abcd", "漢字", "$"])
        #expect(bench.screen.page.lines[0].wraps)
    }

    @Test func `accents and colours follow their letters`() {
        var bench = Bench(4, 3, "ab\(csi)31me\u{301}f\(csi)0mgh\r\n$")
        bench.resize(3, 3)
        #expect(bench.rows == ["abe\u{301}", "fgh", "$"])
        #expect(bench.pen(0, 2).ink == .palette(1))
        #expect(bench.pen(1, 0).ink == .palette(1))
        #expect(bench.pen(1, 1).ink == .standard)
        bench.resize(20, 3)
        #expect(bench.rows == ["abe\u{301}fgh", "$", ""])
    }

    /// `bash` and `zsh` write it again, and count on finding it where they left it.
    @Test func `the line being typed is left to the shell`() {
        var bench = Bench(6, 4, "one\r\n$ abcdefg")
        bench.resize(20, 4)
        #expect(bench.rows == ["one", "$ abcd", "efg", ""])
        #expect(bench.cursor == [2, 3])
        bench.resize(4, 4)
        #expect(bench.rows == ["one", "$ ab", "efg", ""])
    }

    @Test func `a shorter window lets go of the empty rows first`() {
        var bench = Bench(5, 5, "1\r\n2\r\n3")
        bench.resize(5, 3)
        #expect(bench.rows == ["1", "2", "3"])
        #expect(bench.history.isEmpty)
        bench.resize(5, 2)
        #expect(bench.rows == ["2", "3"])
        #expect(bench.history == ["1"])
        #expect(bench.cursor == [1, 1])
    }

    @Test func `a taller window brings lines back, unless the screen had been cleared`() {
        var bench = Bench(5, 2, "1\r\n2\r\n3\r\n4")
        bench.resize(5, 3)
        #expect(bench.rows == ["2", "3", "4"])
        #expect(bench.history == ["1"])
        bench = Bench(5, 2, "1\r\n2\r\n3\r\n4\(csi)H\(csi)2J$")
        bench.resize(5, 3)
        #expect(bench.rows == ["$", "", ""])
        #expect(bench.history == ["1", "2"])
    }

    @Test func `behind a full-screen program too`() {
        var bench = Bench(6, 4, "abcdefghi\r\n$ vi\r\n\(csi)?1049h\(csi)Hline 1\r\n~\r\n~")
        bench.resize(4, 2)
        #expect(bench.rows == ["~", "~"])
        bench.resize(9, 4)
        #expect(bench.rows == ["~", "~", "", ""])
        bench.say("\(csi)?1049l")
        #expect(bench.rows == ["abcdefghi", "$ vi", "", ""])
        #expect(bench.cursor == [2, 0])
    }

    @Test func `a size that makes no sense is brought back to one that does`() {
        var bench = Bench(5, 3, "漢字漢字漢字")
        bench.resize(0, 0)
        #expect(bench.screen.size == GridSize(columns: 2, rows: 1))
        #expect(bench.rows.count == 1)
        bench.resize(1_000_000, 1_000_000)
        #expect(bench.rows.count == 500)
        #expect(bench.screen.page.lines.allSatisfy { $0.cells.count == 1000 })
    }
}

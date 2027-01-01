import Testing
@testable import TerminalKit

struct WritingTests {
    @Test func `a full line waits for the next letter before it goes down`() {
        var bench = Bench(5, 3, "abcde")
        #expect(bench.cursor == [0, 4])
        #expect(!bench.screen.page.lines[0].wraps)
        bench.say("f")
        #expect(bench.rows == ["abcde", "f", ""])
        #expect(bench.screen.page.lines[0].wraps)
        // A full line then a line end makes one line, not two.
        #expect(Bench(5, 3, "abcde\r\nf").rows == ["abcde", "f", ""])
    }

    @Test func `going back from a full line starts at its last letter`() {
        #expect(Bench(5, 2, "abcde\u{08}X").rows == ["abcXe", ""])
        #expect(Bench(5, 2, "abcde\(csi)DX").rows == ["abcXe", ""])
        #expect(Bench(5, 2, "abcde\(csi)KX").rows == ["abcde", "X"])
    }

    @Test func `without wrapping the last column takes every letter`() {
        #expect(Bench(5, 2, "\(csi)?7labcdefgh").rows == ["abcdh", ""])
        #expect(Bench(5, 2, "\(csi)?7labcdéfgé").rows == ["abcdé", ""])
        #expect(Bench(5, 2, "\(csi)?7labcdefgh\(csi)?7hi").rows == ["abcdh", "i"])
    }

    @Test func `inserting pushes the rest of the line`() {
        #expect(Bench(6, 1, "abcd\r\(csi)4hXY\(csi)4lZ").rows == ["XYZbcd"])
        #expect(Bench(6, 1, "abcdef\r\(csi)4h漢").rows == ["漢abcd"])
    }

    @Test func `a letter can be repeated, within reason`() {
        #expect(Bench(10, 1, "-\(csi)4b").rows == ["-----"])
        #expect(Bench(10, 1, "é\(csi)2b").rows == ["ééé"])
        #expect(Bench(10, 1, "\(esc)(0q\(csi)2b").rows == ["───"])
        #expect(Bench(5, 2, "x\(csi)99999999b").rows == ["xxxxx", "x"])
        #expect(Bench(5, 2, "\(csi)5b").rows == ["", ""])
    }

    @Test func `the old way to draw lines`() {
        #expect(Bench(12, 1, "\(esc)(0lqk\(esc)(Blqk").rows == ["┌─┐lqk"])
        // G1 prepared once, then called and left: what TERM=linux and TERM=vt100 do.
        #expect(Bench(12, 1, "\(esc))0a\u{0E}x\u{0F}x").rows == ["a│x"])
        #expect(Bench(12, 1, "\(esc)*0\(esc)Nqq\(esc)nq").rows == ["─q─"])
        #expect(Bench(12, 1, "\(esc)(A#").rows == ["£"])
    }

    @Test func `tabs`() {
        #expect(Bench(20, 1, "a\tb\tc\td").rows == ["a       b       c  d"])
        #expect(Bench(20, 1, "\(csi)5G\(esc)H\r\tX").rows == ["    X"])
        #expect(Bench(20, 1, "\(csi)9G\(csi)g\r\tX").rows == ["                X"])
        #expect(Bench(20, 1, "\(csi)3g\tX").rows == ["                   X"])
        #expect(Bench(20, 1, "\(csi)2IX\(csi)2ZY").rows == ["        Y       X"])
    }

    @Test func `a line feed keeps the column, unless it was asked not to`() {
        #expect(Bench(10, 2, "ab\ncd").rows == ["ab", "  cd"])
        #expect(Bench(10, 2, "\(csi)20hab\ncd").rows == ["ab", "cd"])
        #expect(Bench(10, 2, "ab\(esc)Ecd").rows == ["ab", "cd"])
    }
}

struct WideLetterTests {
    @Test func `takes two columns, and never the edge`() {
        let bench = Bench(5, 2, "a漢字b")
        #expect(bench.rows == ["a漢字", "b"])
        #expect(Bench(5, 2, "abcd漢").rows == ["abcd", "漢"])
        #expect(Bench(5, 2, "abcd漢").screen.page.lines[0].wraps)
        #expect(Bench(4, 1, "漢\(csi)6n").cursor == [0, 2])
    }

    @Test func `half of one never remains`() {
        #expect(Bench(6, 1, "漢字\rx").rows == ["x 字"])
        #expect(Bench(6, 1, "漢字\(csi)2Gx").rows == [" x字"])
        #expect(Bench(6, 1, "漢字\(csi)2G語").rows == [" 語"])
        #expect(Bench(6, 1, "漢字\(csi)2G\(csi)X").rows == ["  字"])
        #expect(Bench(6, 1, "漢字\(csi)2G\(csi)P").rows == [" 字"])
        #expect(Bench(6, 1, "漢字\(csi)2G\(csi)@").rows == ["   字"])
        #expect(Bench(4, 1, "漢字\r\(csi)@").rows == [" 漢"])
    }

    @Test func `accents join the letter before`() {
        #expect(Bench(10, 1, "e\u{301}o").rows == ["e\u{301}o"])
        #expect(Bench(10, 1, "e\u{301}o").cursor == [0, 2])
        #expect(Bench(3, 2, "abe\u{301}").rows == ["abe\u{301}", ""])
        #expect(Bench(10, 1, "漢\u{301}o").rows == ["漢\u{301}o"])
        // Nothing to join.
        #expect(Bench(10, 1, "\u{301}o").rows == ["o"])
    }

    @Test func `emoji`() {
        #expect(Bench(10, 1, "👍o").cursor == [0, 3])
        #expect(Bench(10, 1, "❤\u{FE0F}o").rows == ["❤\u{FE0F}o"])
        // Two columns each, as the programs count them, and a copy puts them together again.
        #expect(Bench(10, 1, "👩\u{200D}💻o").rows == ["👩\u{200D}💻o"])
        #expect(Bench(10, 1, "👩\u{200D}💻o").cursor == [0, 5])
        #expect(Bench(10, 1, "🇫🇷🇧🇪o").rows == ["🇫🇷🇧🇪o"])
        #expect(Bench(10, 1, "🇫🇷🇧🇪o").cursor == [0, 5])
    }

    @Test func `endless accents are not kept`() {
        var bench = Bench(10, 1, "e")
        for _ in 0..<1000 { bench.say(String(repeating: "\u{301}", count: 100)) }
        #expect(bench.rows[0].unicodeScalars.count == 12)
        for _ in 0..<10_000 { bench.say("\re\u{301}") }
        #expect(bench.screen.page.lines[0].clusters.count <= 20)
        #expect(bench.rows[0].hasPrefix("e\u{301}"))
    }

    @Test func `what shows nothing is not kept either`() {
        #expect(Bench(10, 1, "a\u{202E}b\u{200B}\u{2066}c").rows == ["abc"])
    }
}

import Testing
@testable import TerminalKit

struct SwitchingTests {
    @Test(arguments: [47, 1047, 1049])
    func `a full-screen program gives the screen back as it was`(number: Int) {
        var bench = Bench(10, 3, "one\r\ntwo\r\n\(csi)31m$ vi", "\(csi)?\(number)h")
        #expect(bench.rows == ["", "", ""])
        bench.say("\(csi)H\(csi)0m~\r\n~\r\n~\r\n~\r\n~\(csi)2;3r\(csi)4h")
        #expect(bench.rows == ["~", "~", "~"])
        #expect(bench.history.isEmpty)
        bench.say("\(csi)4l\(csi)?\(number)l")
        #expect(bench.rows == ["one", "two", "$ vi"])
        #expect(bench.cursor == [2, 4])
        #expect(bench.screen.page.margins == 0..<3)
        #expect(bench.screen.pen == Pen(ink: .palette(1)))
    }

    @Test func `asking twice for the other screen changes nothing`() {
        var bench = Bench(10, 2, "one\(csi)?1049h\(csi)Htop\(csi)?1049h")
        #expect(bench.rows == ["top", ""])
        bench.say("\(csi)?1049l\(csi)?1049l")
        #expect(bench.rows == ["one", ""])
    }

    @Test func `the shape of the cursor`() {
        let shapes: [(Int, CursorShape, Bool)] = [(0, .block, true), (1, .block, true), (2, .block, false), (3, .underline, true), (4, .underline, false), (5, .bar, true), (6, .bar, false)]
        for (number, shape, blinks) in shapes {
            let modes = Bench(3, 1, "\(csi)6 q\(csi)\(number) q").screen.modes
            #expect(modes.cursorShape == shape)
            #expect(modes.cursorBlinks == blinks)
        }
        // What every full-screen program says when it leaves. A cursor that blinked still does.
        #expect(Bench(3, 1, "\(csi)?25l\(csi)?12l\(csi)?25h").screen.modes == Modes())
        #expect(!Bench(3, 1, "\(csi)?25l").screen.modes.showsCursor)
    }

    @Test func `several switches at once`() {
        let modes = Bench(3, 1, "\(csi)?1;1002;1006;2004;1004h\(esc)=").screen.modes
        #expect(modes.applicationCursorKeys && modes.applicationKeypad && modes.bracketsPaste && modes.reportsFocus && modes.reportsMouseInSGR)
        #expect(modes.mouse == .drags)
        #expect(Bench(3, 1, "\(csi)?1;1002;1006;2004;1004h\(esc)=\(csi)?1;1002;1006;2004;1004l\(esc)>").screen.modes == Modes())
    }

    @Test func `a gentle reset keeps the screen, a full one does not`() {
        var bench = Bench(10, 3, "1\r\n2\r\n3\r\n4\(csi)?1;25;6;7l\(csi)4h\(csi)1;31m\(csi)2;3r\(esc)(0")
        bench.say("\(csi)!p")
        #expect(bench.rows == ["2", "3", "4"])
        #expect(bench.screen.modes == Modes())
        #expect(bench.screen.pen == Pen())
        #expect(bench.screen.letters == CharacterSets())
        #expect(bench.screen.page.margins == 0..<3)

        bench.say("\(csi)?1049h\(csi)?1000h\(esc)]0;x\u{07}\(esc)c")
        #expect(bench.rows == ["", "", ""])
        #expect(bench.cursor == [0, 0])
        #expect(bench.history.isEmpty)
        #expect(!bench.screen.isOnOtherPage)
        #expect(bench.screen.modes == Modes())
        #expect(bench.screen.title.isEmpty)
    }

    @Test(arguments: ["\(csi)?3h", "\(csi)?40h\(csi)?3h", "\(csi)8;50;200t", "\(csi)4;500;900t", "\(csi)3;0;0t", "\(csi)2t", "\(csi)9;1t"])
    func `the size of the window is not for the machine to choose`(words: String) {
        let bench = Bench(10, 3, "abc", words)
        #expect(bench.screen.size == GridSize(columns: 10, rows: 3))
        #expect(bench.rows == ["abc", "", ""])
    }
}

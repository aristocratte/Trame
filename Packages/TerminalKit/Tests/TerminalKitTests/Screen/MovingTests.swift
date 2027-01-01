import Testing
@testable import TerminalKit

struct MovingTests {
    @Test(arguments: [
        ("\(csi)3;4H", [2, 3]), ("\(csi)3;4f", [2, 3]), ("\(csi)H", [0, 0]), ("\(csi);4H", [0, 3]), ("\(csi)99;99H", [4, 9]), ("\(csi)0;0H", [0, 0]),
        ("\(csi)3;4H\(csi)A", [1, 3]), ("\(csi)3;4H\(csi)0A", [1, 3]), ("\(csi)3;4H\(csi)9A", [0, 3]), ("\(csi)3;4H\(csi)2B", [4, 3]), ("\(csi)3;4H\(csi)9e", [4, 3]),
        ("\(csi)3;4H\(csi)2C", [2, 5]), ("\(csi)3;4H\(csi)9a", [2, 9]), ("\(csi)3;4H\(csi)2D", [2, 1]), ("\(csi)3;4H\(csi)9D", [2, 0]),
        ("\(csi)3;4H\(csi)E", [3, 0]), ("\(csi)3;4H\(csi)2F", [0, 0]), ("\(csi)3;4H\(csi)7G", [2, 6]), ("\(csi)3;4H\(csi)7`", [2, 6]), ("\(csi)3;4H\(csi)2d", [1, 3]),
        ("\(csi)3;4H\r", [2, 0]), ("\(csi)3;4H\u{08}", [2, 2]), ("\r\u{08}", [0, 0]),
        ("\(csi)3;4H\(esc)D", [3, 3]), ("\(csi)3;4H\(esc)M", [1, 3]), ("\(csi)3;4H\(esc)E", [3, 0]),
    ])
    func `the cursor goes where it is told, and stays on the screen`(words: String, place: [Int]) {
        #expect(Bench(10, 5, words).cursor == place)
    }

    @Test func `it comes back where it was kept, with its pen`() {
        for (keep, restore) in [("\(esc)7", "\(esc)8"), ("\(csi)s", "\(csi)u"), ("\(csi)?1048h", "\(csi)?1048l")] {
            let bench = Bench(10, 3, "\(csi)2;3H\(csi)1;31m\(keep)\(csi)H\(csi)0m\(restore)x")
            #expect(bench.rows == ["", "  x", ""])
            #expect(bench.pen(1, 2) == Pen(ink: .palette(1), traits: .bold))
        }
        #expect(Bench(10, 3, "abc\(esc)8").cursor == [0, 0])
        // On the edge, it still waits for the next letter.
        #expect(Bench(3, 2, "abc\(esc)7\r\(esc)8d").rows == ["abc", "d"])
    }

    @Test func `only the rows between the margins scroll`() {
        let five = "1\r\n2\r\n3\r\n4\r\n5"
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)4;1H\n").rows == ["1", "3", "4", "", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)2;1H\(esc)M").rows == ["1", "", "2", "3", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)S").rows == ["1", "3", "4", "", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)2T").rows == ["1", "", "", "2", "5"])
        // Below the margins, nothing moves.
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)5;1H\nX").rows == ["1", "2", "3", "4", "X"])
        #expect(Bench(5, 5, five, "\(csi)2;4r").cursor == [0, 0])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)3H\(csi)9A").cursor == [1, 0])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)3H\(csi)9B").cursor == [3, 0])
    }

    @Test(arguments: ["\(csi)4;2r", "\(csi)3;3r", "\(csi)90;99r", "\(csi)r", "\(csi)0;0r", "\(csi)2;4r\(csi)1;99r"])
    func `margins that make no sense are the whole screen`(words: String) {
        #expect(Bench(5, 5, words).screen.page.margins == 0..<5)
    }

    @Test func `rows can be counted from the margins`() {
        let bench = Bench(5, 5, "\(csi)2;4r\(csi)?6h")
        #expect(bench.cursor == [1, 0])
        #expect(Bench(5, 5, "\(csi)2;4r\(csi)?6h\(csi)9;2H").cursor == [3, 1])
        #expect(Bench(5, 5, "\(csi)2;4r\(csi)?6h\(csi)?6l").cursor == [0, 0])
    }

    @Test func `lines are inserted and removed at the cursor`() {
        let five = "1\r\n2\r\n3\r\n4\r\n5"
        #expect(Bench(5, 5, five, "\(csi)2;1H\(csi)2L").rows == ["1", "", "", "2", "3"])
        #expect(Bench(5, 5, five, "\(csi)2;1H\(csi)2M").rows == ["1", "4", "5", "", ""])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)3;3H\(csi)L").rows == ["1", "2", "", "3", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)3;3H\(csi)M").rows == ["1", "2", "4", "", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;4r\(csi)5;3H\(csi)M").rows == ["1", "2", "3", "4", "5"])
        #expect(Bench(5, 5, five, "\(csi)2;3H\(csi)L").cursor == [1, 0])
    }
}

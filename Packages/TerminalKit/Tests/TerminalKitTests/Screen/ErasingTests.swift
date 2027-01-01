import Testing
@testable import TerminalKit

struct ErasingTests {
    private let three = "abcde\r\nfghij\r\nklmno\(csi)2;3H"

    @Test func `parts of a line`() {
        #expect(Bench(5, 3, three, "\(csi)K").rows == ["abcde", "fg", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)1K").rows == ["abcde", "   ij", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)2K").rows == ["abcde", "", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)?K").rows == ["abcde", "fg", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)2X").rows == ["abcde", "fg  j", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)2P").rows == ["abcde", "fgj", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)2@").rows == ["abcde", "fg  h", "klmno"])
    }

    @Test func `parts of the screen`() {
        #expect(Bench(5, 3, three, "\(csi)J").rows == ["abcde", "fg", ""])
        #expect(Bench(5, 3, three, "\(csi)1J").rows == ["", "   ij", "klmno"])
        #expect(Bench(5, 3, three, "\(csi)2J").rows == ["", "", ""])
        #expect(Bench(5, 3, three, "\(csi)2J").cursor == [1, 2])
        #expect(Bench(3, 2, "\(esc)#8").rows == ["EEE", "EEE"])
    }

    @Test func `the ground being written on fills what is erased`() {
        let blue = Pen(ground: .palette(4))
        #expect(Bench(5, 2, "\(csi)1;4;31;44m\(csi)K").pen(0, 4) == blue)
        #expect(Bench(5, 2, "ab\(csi)44m\r\(csi)P").pen(0, 4) == blue)
        #expect(Bench(5, 2, "ab\(csi)44m\r\(csi)@").pen(0, 0) == blue)
        #expect(Bench(5, 2, "\(csi)44m\(csi)2;1H\n").pen(1, 3) == blue)
        #expect(Bench(5, 2, "\(csi)44m\(csi)L").pen(0, 3) == blue)
        #expect(Bench(5, 2, "\(csi)44m\(csi)J").pen(1, 0) == blue)
        #expect(Bench(5, 2, "\(csi)44m\(csi)?1049h").pen(1, 0) == blue)
    }

    @Test func `what was scrolled away can be erased too`() {
        var bench = Bench(5, 2, "1\r\n2\r\n3")
        #expect(bench.history == ["1"])
        bench.say("\(csi)3J")
        #expect(bench.history.isEmpty)
        #expect(bench.rows == ["2", "3"])
    }

    @Test func `clearing keeps the line being typed`() {
        var bench = Bench(5, 3, "1\r\n2\r\n3\r\n$ ls -la")
        bench.change { $0.clear() }
        #expect(bench.rows == ["$ ls ", "-la", ""])
        #expect(bench.cursor == [1, 3])
        #expect(bench.history.isEmpty)
    }

    @Test func `clearing leaves a full-screen program alone`() {
        var bench = Bench(5, 2, "1\r\n2\r\n3", "\(csi)?1049h\(csi)Hvim")
        bench.change { $0.clear() }
        #expect(bench.rows == ["vim", ""])
        #expect(bench.history.isEmpty)
    }
}

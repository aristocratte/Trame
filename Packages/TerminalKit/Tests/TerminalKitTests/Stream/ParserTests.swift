import Testing
@testable import TerminalKit

struct ParserTests {
    /// A bit of everything a program says.
    private static let speech = "ab\(csi)1;31mc\(csi)0m é漢👍🏽\r\n\(esc)(0qqq\(esc)(B\(esc)]0;titre é\u{07}\(csi)?25l\(csi)3;2Hx\(esc)P1$r0m\(esc)\\\(csi)2 qz"

    @Test func `a stream cut anywhere says the same thing`() {
        let bytes = Array(Self.speech.utf8)
        let whole = Bench(20, 4, Self.speech)
        for cut in 1..<bytes.count {
            var bench = Bench(20, 4)
            bench.say(Array(bytes[..<cut]))
            bench.say(Array(bytes[cut...]))
            #expect(bench.rows == whole.rows, "cut after \(cut) bytes")
            #expect(bench.cursor == whole.cursor)
            #expect(bench.screen.title == "titre é")
            #expect(bench.screen.modes == whole.screen.modes)
        }
        var bytewise = Bench(20, 4)
        for byte in bytes { bytewise.say([byte]) }
        #expect(bytewise.rows == whole.rows)
        #expect(whole.rows == ["abc é漢👍🏽", "───", " xz", ""])
    }

    @Test(arguments: [
        ([0x61, 0xFF, 0x62], "a\u{FFFD}b"),
        // Cut short by a letter, by a command, by the beginning of another one.
        ([0xE2, 0x82, 0x41], "\u{FFFD}A"),
        ([0xE2, 0x82, 0x1B, 0x5B, 0x6D, 0x41], "\u{FFFD}A"),
        ([0xE2, 0x82, 0xE2, 0x82, 0xAC], "\u{FFFD}€"),
        // Written too long, half of a pair of UTF-16, beyond the last letter.
        ([0xC0, 0xAF], "\u{FFFD}\u{FFFD}"),
        ([0xE0, 0x80, 0xAF], "\u{FFFD}\u{FFFD}\u{FFFD}"),
        ([0xED, 0xA0, 0x80], "\u{FFFD}\u{FFFD}\u{FFFD}"),
        ([0xF4, 0x90, 0x80, 0x80], "\u{FFFD}\u{FFFD}\u{FFFD}\u{FFFD}"),
    ] as [([UInt8], String)])
    func `bytes that are not a letter show as one that is missing`(bytes: [UInt8], text: String) {
        var bench = Bench()
        bench.say(bytes)
        #expect(bench.rows[0] == text)
    }

    @Test(arguments: [
        // Cancelled, or cut by another command.
        "\(csi)31\u{18}ok", "\(csi)31\u{1A}ok", "\(csi)1;\(csi)0mok", "\(esc)\(esc)\(csi)mok",
        // Unknown, or out of order.
        "\(csi)?1;2;3zok", "\(csi)1?2hok", "\(csi)1$2hok", "\(csi) !pok", "\(csi)>4;2mok", "\(csi)=1cok", "\(esc)%Gok", "\(esc)(%5ok", "\(esc)lok",
        "\(csi)[ok", "\(csi)9;5]ok",
        // Pictures, settings and messages for somebody else.
        "\(esc)Pq#0;2;0;0;0#0~~@@vv\(esc)\\ok", "\(esc)_Gf=24;AAAA\(esc)\\ok", "\(esc)^private\(esc)\\ok", "\(esc)Xstring\(esc)\\ok",
        "\u{90}q\u{9C}ok", "\u{9B}0mok",
        // What only the console of Linux says, without an end.
        "\(esc)]Rok", "\(esc)]P0123456ok",
        // A letter where a number was expected.
        "\(csi)3\u{9C}ok",
    ])
    func `a command that means nothing leaves no trace`(words: String) {
        let bench = Bench(20, 2, words)
        #expect(bench.rows == ["ok", ""])
        #expect(bench.pen(0, 0) == Pen())
        #expect(bench.screen.modes == Modes())
    }

    @Test func `what moves the cursor works in the middle of a command`() {
        let bench = Bench(10, 1, "abc\(csi)3\r1mok")
        #expect(bench.rows == ["okc"])
        #expect(bench.pen(0, 0) == Pen(ink: .palette(1)))
    }

    @Test func `text in the middle of a command is not lost`() {
        #expect(Bench(10, 1, "\(csi)12é").rows == ["é"])
    }

    @Test func `numbers beyond reason are brought back to it`() {
        let digits = String(repeating: "9", count: 50_000)
        var bench = Bench(10, 3, "a\(csi)\(digits);\(digits)Hb")
        #expect(bench.rows == ["a", "", "         b"])
        bench.say("\(csi)\(digits)A\(csi)\(digits)Dc\(csi)\(digits)Xd\(csi)\(digits)@\(csi)\(digits)Pe\(csi)\(digits)S\(csi)\(digits)T\(csi)\(digits)L\(csi)\(digits)M\(csi)\(digits)I\(csi)\(digits)Z")
        bench.say("\(csi)\(digits)b\(csi)\(digits);\(digits)r\(csi)\(digits)C\(csi)\(digits)B")
        #expect(bench.cursor == [2, 9])
    }

    @Test func `a command with too many numbers keeps the first ones`() {
        let numbers = "31;" + String(repeating: "0;", count: 5000) + "1"
        #expect(Bench(10, 1, "\(csi)\(numbers)m\(csi)1;31\(String(repeating: ";1", count: 40));0;44mx").pen(0, 0) == Pen(ink: .palette(1), traits: .bold))
    }

    @Test func `a title that never ends is not kept`() {
        var bench = Bench(10, 1, "\(esc)]0;")
        for _ in 0..<100 { bench.say(String(repeating: "x", count: 10_000)) }
        bench.say("\u{07}ok")
        #expect(bench.rows == ["ok"])
        #expect(bench.screen.title.count == 200)
    }
}

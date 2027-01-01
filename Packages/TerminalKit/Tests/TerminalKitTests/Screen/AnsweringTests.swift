import Testing
@testable import TerminalKit

struct AnsweringTests {
    private static let colors = Colors(
        text: RGB(red: 0xF2, green: 0xF2, blue: 0xF3), background: RGB(red: 0x13, green: 0x13, blue: 0x14), cursor: RGB(red: 0xF2, green: 0x68, blue: 0x2A),
        selection: RGB(red: 0, green: 0, blue: 0), palette: []
    )

    @Test(arguments: [
        ("\(csi)c", "\(csi)?1;2c"), ("\(csi)0c", "\(csi)?1;2c"), ("\(esc)Z", "\(csi)?1;2c"), ("\(csi)>c", "\(csi)>0;277;0c"),
        ("\(csi)5n", "\(csi)0n"), ("\(csi)2;3H\(csi)6n", "\(csi)2;3R"), ("\(csi)2;3H\(csi)?6n", "\(csi)?2;3R"),
        // On the edge, the cursor is still on the last column.
        ("abcdefghij\(csi)6n", "\(csi)1;10R"),
        ("\(csi)2;3r\(csi)?6h\(csi)6n", "\(csi)1;1R"),
        // How `resize` learns the size of the screen.
        ("\(esc)7\(csi)r\(csi)999;999H\(csi)6n", "\(csi)4;10R"),
        ("\(csi)?25$p", "\(csi)?25;1$y"), ("\(csi)?25l\(csi)?25$p", "\(csi)?25;2$y"), ("\(csi)?2026$p", "\(csi)?2026;2$y"), ("\(csi)?1049$p", "\(csi)?1049;2$y"), ("\(csi)?1002h\(csi)?1002$p", "\(csi)?1002;1$y"),
        ("\(csi)?31337$p", "\(csi)?31337;0$y"),
        ("\(esc)]10;?\u{07}", "\(esc)]10;rgb:f2f2/f2f2/f3f3\u{07}"), ("\(esc)]11;?\(esc)\\", "\(esc)]11;rgb:1313/1313/1414\(esc)\\"), ("\(esc)]12;?\u{07}", "\(esc)]12;rgb:f2f2/6868/2a2a\u{07}"),
    ])
    func `what a terminal owes to who asks`(question: String, answer: String) {
        var bench = Bench(10, 4)
        bench.change { $0.colors = Self.colors }
        bench.say(question)
        #expect(bench.answers() == answer)
        #expect(bench.answers().isEmpty)
    }

    /// Each of these once made a terminal type something for the machine.
    @Test(arguments: [
        "\(esc)]52;c;?\u{07}", "\(esc)]52;c;cm0gLXJmIC8K\u{07}", "\(esc)]52;p;?\(esc)\\",
        "\(esc)]0;rm -rf /\u{07}\(csi)21t", "\(esc)]2;x\u{07}\(csi)20t", "\(csi)18t", "\(csi)14t",
        "\(esc)]8;;https://example.com\u{07}link\(esc)]8;;\u{07}", "\(esc)]4;1;?\u{07}", "\(esc)]11;#ff0000\u{07}", "\(esc)]10;rm -rf /\u{07}",
        "\(esc)P$qrm -rf /\(esc)\\", "\(esc)P$qm\(esc)\\", "\(esc)P+q524742\(esc)\\", "\(esc)_Ga=q;AAAA\(esc)\\", "\u{05}", "\(csi)?1c", "\(csi)=c", "\(csi)>q", "\(csi)x", "\(csi)0;0;0;0;0T",
        "\(esc)]1337;ReportVariable=session.name\u{07}", "\(esc)]7;file:///etc/passwd\u{07}", "\(esc)]50;?\u{07}",
    ])
    func `nothing else is answered`(words: String) {
        var bench = Bench(20, 2)
        bench.change { $0.colors = Self.colors }
        bench.say(words)
        #expect(bench.answers().isEmpty)
        #expect(bench.screen.colors == Self.colors)
    }

    @Test func `a machine that asks without end is not answered without end`() {
        var bench = Bench()
        bench.say(String(repeating: "\(csi)6n", count: 100_000))
        #expect(bench.answers().utf8.count < 5000)
        bench.say("\(csi)6n")
        #expect(bench.answers() == "\(csi)1;1R")
    }

    @Test func `the title is one line, made of letters`() {
        #expect(Bench(9, 1, "\(esc)]0;root@pve: ~ é漢\u{07}").screen.title == "root@pve: ~ é漢")
        #expect(Bench(9, 1, "\(esc)]2;a;b\(esc)\\ok").screen.title == "a;b")
        #expect(Bench(9, 1, "\(esc)]1;icon\u{07}").screen.title.isEmpty)
        #expect(Bench(9, 1, "\(esc)]0;a\nb\u{202E}c\u{85}d\u{07}").screen.title == "abcd")
        #expect(Bench(9, 1, "\(esc)]0;\(String(repeating: "x", count: 3000))\u{07}").screen.title.count == 200)
        #expect(Bench(9, 1, "\(esc)]0;kept\u{07}\(esc)]0;lost\u{18}ok").screen.title == "kept")
    }

    @Test func `vim gives back the title it found`() {
        var bench = Bench(9, 1, "\(esc)]0;shell\u{07}\(csi)22;0;0t\(csi)22;1t\(esc)]0;vim\u{07}")
        #expect(bench.screen.title == "vim")
        bench.say("\(csi)23;1t\(csi)23;0;0t")
        #expect(bench.screen.title == "shell")
        bench.say(String(repeating: "\(csi)22t", count: 1000))
        #expect(bench.screen.savedTitles.count == 10)
    }
}

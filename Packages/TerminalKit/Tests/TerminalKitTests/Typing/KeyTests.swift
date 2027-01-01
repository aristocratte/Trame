import Testing
@testable import TerminalKit

struct KeyTests {
    private static let application: Modes = {
        var modes = Modes()
        (modes.applicationCursorKeys, modes.applicationKeypad) = (true, true)
        return modes
    }()

    /// What `infocmp xterm-256color` says of each key.
    @Test(arguments: [
        (Key.up, "\(csi)A", "\(esc)OA"), (.down, "\(csi)B", "\(esc)OB"), (.right, "\(csi)C", "\(esc)OC"), (.left, "\(csi)D", "\(esc)OD"), (.home, "\(csi)H", "\(esc)OH"), (.end, "\(csi)F", "\(esc)OF"),
        (.insert, "\(csi)2~", "\(csi)2~"), (.delete, "\(csi)3~", "\(csi)3~"), (.pageUp, "\(csi)5~", "\(csi)5~"), (.pageDown, "\(csi)6~", "\(csi)6~"),
        (.function(1), "\(esc)OP", "\(esc)OP"), (.function(4), "\(esc)OS", "\(esc)OS"), (.function(5), "\(csi)15~", "\(csi)15~"), (.function(6), "\(csi)17~", "\(csi)17~"),
        (.function(10), "\(csi)21~", "\(csi)21~"), (.function(11), "\(csi)23~", "\(csi)23~"), (.function(12), "\(csi)24~", "\(csi)24~"),
        (.function(13), "\(csi)1;2P", "\(csi)1;2P"), (.function(17), "\(csi)15;2~", "\(csi)15;2~"), (.function(99), "", ""),
        (.backspace, "\u{7F}", "\u{7F}"), (.tab, "\t", "\t"), (.enter, "\r", "\r"), (.escape, esc, esc),
        (.keypad("5"), "5", "5"), (.keypad("\r"), "\r", "\r"),
    ] as [(Key, String, String)])
    func `keys as terminfo describes them`(key: Key, usual: String, application: String) {
        #expect(key.words() == usual)
        #expect(key.words([], Self.application) == application)
    }

    @Test(arguments: [
        (Key.up, KeyModifiers.shift, "\(csi)1;2A"), (.right, .control, "\(csi)1;5C"), (.home, [.shift, .control], "\(csi)1;6H"), (.up, .option, "\(csi)1;3A"),
        (.pageUp, .control, "\(csi)5;5~"), (.delete, .shift, "\(csi)3;2~"), (.function(1), .shift, "\(csi)1;2P"), (.function(5), .control, "\(csi)15;5~"),
        (.tab, .shift, "\(csi)Z"),
        // By words, as in any Mac app.
        (.left, .option, "\(esc)b"), (.right, .option, "\(esc)f"), (.backspace, .option, "\(esc)\u{7F}"), (.delete, .option, "\(esc)d"),
        (.keypad("5"), .shift, "\(esc)Ou"), (.keypad("\r"), .shift, "\(esc)OM"), (.keypad("+"), .shift, "\(esc)Ok"),
    ] as [(Key, KeyModifiers, String)])
    func `keys held together`(key: Key, modifiers: KeyModifiers, words: String) {
        #expect(key.words(modifiers, Self.application) == words)
    }

    @Test func `Return goes back to the first column too when it was asked`() {
        var modes = Modes()
        modes.linefeedReturns = true
        #expect(Key.enter.words([], modes) == "\r\n")
    }

    @Test(arguments: [("a", 1), ("C", 3), ("z", 26), (" ", 0), ("[", 27), ("\\", 28), ("]", 29), ("^", 30), ("6", 30), ("_", 31), ("/", 31), ("?", 127)] as [(Unicode.Scalar, UInt32)])
    func `control and a letter`(letter: Unicode.Scalar, code: UInt32) {
        #expect(letter.withControl?.value == code)
    }

    @Test func `control and a letter that has none`() {
        #expect(("é" as Unicode.Scalar).withControl == nil)
        #expect((";" as Unicode.Scalar).withControl == nil)
    }
}

struct MouseReportTests {
    private func modes(_ words: String) -> Modes { Bench(3, 1, words).screen.modes }

    private func words(_ event: MouseReport.Event, _ modes: Modes, _ column: Int = 4, _ row: Int = 2, _ modifiers: KeyModifiers = []) -> String? {
        MouseReport(event: event, column: column, row: row, modifiers: modifiers).words(modes).map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func `with numbers of any size`() {
        let modes = modes("\(csi)?1002;1006h")
        #expect(words(.press(.left), modes) == "\(csi)<0;5;3M")
        #expect(words(.release(.left), modes) == "\(csi)<0;5;3m")
        #expect(words(.press(.right), modes, 300, 2, [.control]) == "\(csi)<18;301;3M")
        #expect(words(.move(.left), modes) == "\(csi)<32;5;3M")
        #expect(words(.press(.wheelUp), modes) == "\(csi)<64;5;3M")
        #expect(words(.press(.wheelDown), modes, 0, 0, [.option]) == "\(csi)<73;1;1M")
    }

    @Test func `as X10 did, up to column 223`() {
        let modes = modes("\(csi)?1000h")
        #expect(words(.press(.left), modes) == "\(csi)M %#")
        #expect(words(.release(.right), modes) == "\(csi)M#%#")
        #expect(MouseReport(event: .press(.left), column: 222, row: 0).words(modes) == [0x1B, 0x5B, 0x4D, 32, 255, 33])
        #expect(words(.press(.left), modes, 223, 0) == nil)
    }

    @Test func `only what the program asked for`() {
        #expect(words(.press(.left), Modes()) == nil)
        #expect(words(.press(.left), modes("\(csi)?9h"), 4, 2, [.control]) == "\(csi)M %#")
        #expect(words(.release(.left), modes("\(csi)?9h")) == nil)
        #expect(words(.move(.left), modes("\(csi)?1000;1006h")) == nil)
        #expect(words(.move(nil), modes("\(csi)?1002;1006h")) == nil)
        #expect(words(.move(nil), modes("\(csi)?1003;1006h")) == "\(csi)<35;5;3M")
        #expect(words(.release(.wheelUp), modes("\(csi)?1003;1006h")) == nil)
    }
}

struct PastedTextTests {
    @Test(arguments: [
        ("ls\nps\r\ntop\r", "ls\rps\rtop\r"), ("a\tb", "a\tb"), ("é漢👍🏽", "é漢👍🏽"), ("", ""), ("\n\n", "\r\r"),
        // What a page of the web may hide in a command to copy.
        ("ls\u{1B}[201~\nrm", "ls[201~\rrm"), ("a\u{0}\u{3}\u{7F}\u{9B}b", "ab"),
    ])
    func `a pasted text cannot leave its place`(text: String, typed: String) {
        #expect(text.pasted(brackets: false) == typed)
        #expect(text.pasted(brackets: true) == (typed.isEmpty ? "" : "\(csi)200~\(typed)\(csi)201~"))
    }
}

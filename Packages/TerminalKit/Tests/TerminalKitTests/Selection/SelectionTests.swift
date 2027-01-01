import Testing
@testable import TerminalKit

struct SelectionTests {
    private func marked(_ screen: Screen, _ grain: Selection.Grain, _ places: (Int, Int)...) -> String {
        var selection = Selection(from: Place(line: places[0].0, column: places[0].1), by: grain, in: screen)
        for place in places.dropFirst() { selection.extend(to: Place(line: place.0, column: place.1), in: screen) }
        return screen.text(in: selection.range)
    }

    @Test func `letters, in either direction`() {
        let screen = Bench(10, 3, "one two\r\nthree").screen
        #expect(marked(screen, .letters, (0, 4), (0, 7)) == "two")
        #expect(marked(screen, .letters, (0, 7), (0, 4)) == "two")
        #expect(marked(screen, .letters, (0, 4), (1, 3)) == "two\nthr")
        #expect(marked(screen, .letters, (1, 3), (0, 4)) == "two\nthr")
        #expect(marked(screen, .letters, (0, 4), (0, 4)) == "")
        #expect(marked(screen, .letters, (0, 0), (2, 10)) == "one two\nthree\n")
    }

    @Test(arguments: [
        ("vi /etc/pve/lxc/109.conf now", 12, "/etc/pve/lxc/109.conf"), ("2: eth0: <UP>", 4, "eth0"), ("2: eth0: <UP>", 7, "eth0:"), ("at 192.168.1.10:8006, ok", 9, "192.168.1.10:8006"),
        ("\"root@pam\"", 3, "root@pam"), ("done.", 1, "done"), ("a (b) c", 2, "("), ("a  b", 1, ""), ("ab", 9, ""), ("vm-110-disk-0,size=32G", 3, "vm-110-disk-0"),
        ("│ été │", 3, "été"), ("dire 漢字、漢", 5, "漢字"), ("dire 漢字、漢", 6, "漢字"), ("dire 漢字、漢", 9, "、"),
    ])
    func `a word is what one wants to copy`(line: String, column: Int, word: String) {
        #expect(marked(Bench(40, 1, line).screen, .words, (0, column)) == word)
    }

    @Test func `a word cut by the edge is whole`() {
        let screen = Bench(8, 4, "cd /usr/share/doc\r\nls").screen
        #expect(marked(screen, .words, (1, 0)) == "/usr/share/doc")
        #expect(marked(screen, .words, (0, 5)) == "/usr/share/doc")
        // A line that is only full does not go on in the next one.
        #expect(marked(Bench(4, 2, "abcd\r\nefgh").screen, .words, (0, 1)) == "abcd")
    }

    @Test func `dragging by words and by lines keeps what the first click took`() {
        let screen = Bench(20, 3, "one two three\r\nfour five\r\nsix").screen
        #expect(marked(screen, .words, (0, 5), (0, 9)) == "two three")
        #expect(marked(screen, .words, (0, 5), (0, 1)) == "one two")
        #expect(marked(screen, .lines, (1, 5)) == "four five")
        #expect(marked(screen, .lines, (1, 5), (0, 1)) == "one two three\nfour five")
        #expect(marked(screen, .lines, (1, 5), (2, 9)) == "four five\nsix")
    }

    @Test func `a copy is what the program wrote, not what the edge made of it`() {
        #expect(marked(Bench(5, 3, "abcdefgh\r\nij").screen, .letters, (0, 0), (2, 5)) == "abcdefgh\nij")
        #expect(marked(Bench(5, 3, "abcd漢字").screen, .letters, (0, 0), (2, 5)) == "abcd漢字\n")
        // Spaces at the end of a line are padding, unless they alone were marked.
        #expect(marked(Bench(9, 2, "ab   \r\ncd").screen, .letters, (0, 0), (1, 2)) == "ab\ncd")
        #expect(marked(Bench(9, 2, "ab   \r\ncd").screen, .letters, (0, 0), (0, 4)) == "ab  ")
        #expect(marked(Bench(9, 1, "e\u{301}漢👍🏽🇫🇷").screen, .letters, (0, 0), (0, 9)) == "e\u{301}漢👍🏽🇫🇷")
    }

    @Test func `half a wide letter is never marked`() {
        let screen = Bench(9, 1, "a漢b").screen
        #expect(marked(screen, .letters, (0, 0), (0, 2)) == "a")
        #expect(marked(screen, .letters, (0, 2), (0, 4)) == "漢b")
    }

    @Test func `everything, history included`() {
        let screen = Bench(5, 2, "1\r\n2\r\n3\r\n").screen
        #expect(screen.text(in: Selection(everythingIn: screen).range) == "1\n2\n3")
        #expect(Selection(everythingIn: Bench(5, 2).screen).range.lowerBound == Place(line: 0, column: 0))
    }

    @Test func `the part of each line that is marked`() {
        let screen = Bench(10, 4, "one\r\ntwo\r\nthree").screen
        var selection = Selection(from: Place(line: 0, column: 1), by: .letters, in: screen)
        #expect(selection.columns(ofLine: 0, width: 10) == nil)
        selection.extend(to: Place(line: 2, column: 3), in: screen)
        #expect([0, 1, 2, 3].map { selection.columns(ofLine: $0, width: 10) } == [1..<10, 0..<10, 0..<3, nil])
    }
}

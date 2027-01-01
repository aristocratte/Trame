import CoreGraphics
import Foundation
import Testing
@testable import TerminalKit

struct LookTests {
    private static func grey(_ value: UInt8) -> RGB { RGB(red: value, green: value, blue: value) }
    private let colors = Colors(
        text: grey(200), background: grey(20), cursor: RGB(red: 242, green: 104, blue: 42), selection: grey(60),
        palette: Colors.palette(startingWith: (0..<16).map { grey(UInt8($0)) })
    )

    @Test func `the colours a pen asks for`() {
        #expect(colors.look(of: Pen()) == Look(ink: Self.grey(200), ground: Self.grey(20)))
        #expect(colors.look(of: Pen(ink: .palette(4), ground: .palette(9))) == Look(ink: Self.grey(4), ground: Self.grey(9)))
        // Bold makes the first eight bright.
        #expect(colors.look(of: Pen(ink: .palette(4), traits: .bold)).ink == Self.grey(12))
        #expect(colors.look(of: Pen(ink: .palette(12), traits: .bold)).ink == Self.grey(12))
        #expect(colors.look(of: Pen(ground: .palette(4), traits: .bold)).ground == Self.grey(4))
        #expect(colors.look(of: Pen(ink: .exact(RGB(red: 1, green: 2, blue: 3)))).ink == RGB(red: 1, green: 2, blue: 3))
        #expect(colors.look(of: Pen(traits: .inverse)) == Look(ink: Self.grey(20), ground: Self.grey(200)))
        #expect(colors.look(of: Pen(traits: .dim)).ink == Self.grey(119))
        #expect(colors.look(of: Pen(), isReversed: true) == Look(ink: Self.grey(20), ground: Self.grey(200)))
    }

    @Test func `what is marked can still be read`() {
        #expect(colors.markedLook(of: Pen(ink: .palette(9))) == Look(ink: Self.grey(9), ground: Self.grey(60)))
        // Dark letters on a light ground, brought to a dark one.
        #expect(colors.markedLook(of: Pen(ink: .palette(0), ground: .palette(15))).ink == Self.grey(200))
        #expect(colors.markedLook(of: Pen(traits: .inverse)).ink == Self.grey(200))
    }

    @Test func `the 256 colours, sixteen of them from the app`() {
        #expect(colors.palette.count == 256)
        #expect(colors.palette[16] == Self.grey(0))
        #expect(colors.palette[208] == RGB(red: 255, green: 135, blue: 0))
        #expect(colors.palette[232] == Self.grey(8))
        #expect(colors.palette[255] == Self.grey(238))
        // Too few or too many given: the others stay in their place.
        #expect(Colors.palette(startingWith: [Self.grey(1)])[1] == RGB(red: 205, green: 0, blue: 0))
        #expect(Colors.palette(startingWith: Array(repeating: Self.grey(1), count: 40)).count == 256)
    }

    @Test func `the cursor starts lit, and starts again when something happens`() {
        let blink = Blink(start: 100)
        #expect([100, 100.5, 100.6, 101, 101.2].map(blink.isLit) == [true, true, false, false, true])
        #expect(abs(blink.rest(at: 100.5) - 0.06) < 0.001)
        #expect(blink.isLit(at: 99))
    }

    @Test func `only what differs is drawn again`() {
        func picture(_ stamps: [Int], offset: CGFloat = 0, cursor: Int? = nil) -> Picture {
            let mark = CursorMark(columns: 0..<1, shape: .block, isHollow: false)
            return Picture(
                frame: .init(offset: offset, size: GridSize(columns: 9, rows: 3), isReversed: false, isMouseTaken: false),
                rows: stamps.enumerated().map { .init(number: 10 + $0, stamp: $1, marked: nil, cursor: cursor == $0 ? mark : nil) }, firstNumber: 0
            )
        }
        #expect(picture([1, 1, 1]).changes(since: nil) == nil)
        #expect(picture([1, 1, 1]).changes(since: picture([1, 1, 1])) == [])
        #expect(picture([1, 2, 1]).changes(since: picture([1, 1, 1])) == [11])
        // The cursor leaves one line for another.
        #expect(picture([1, 1, 1], cursor: 2).changes(since: picture([1, 1, 1], cursor: 0)) == [10, 12])
        #expect(picture([1, 1, 1], offset: 4).changes(since: picture([1, 1, 1])) == nil)
    }

    @Test func `the wheel keeps what is less than a step`() {
        var wheel = Wheel(.arrows)
        #expect([0.4, 0.4, 0.4, 2, -0.1, -1].map { wheel.steps($0, each: 1) } == [0, 0, 1, 2, 0, -1])
    }
}

struct ReadableTextTests {
    private let screen = Bench(8, 3, "0\r\n1 é\r\n漢👍🏽b\r\n$ l").screen

    @Test func `one text, that knows its lines`() {
        let readable = ReadableText(screen)
        #expect(readable.text == "0\n1 é\n漢👍🏽b\n$ l\n")
        #expect(readable.length == readable.text.utf16.count)
        #expect((0..<readable.lineCount).map { readable.string(in: readable.range(ofLine: $0)) } == ["0\n", "1 é\n", "漢👍🏽b\n", "$ l\n"])
        #expect([0, 1, 2, 5, 6, 99].map(readable.line) == [0, 0, 1, 1, 2, 3])
        #expect(readable.string(in: NSRange(location: 3, length: 999)) == nil)
    }

    @Test func `letters and columns, in both directions`() {
        let readable = ReadableText(screen)
        #expect(readable.index(of: screen.cursorPlace, in: screen) == readable.length - 1)
        for (place, index) in [(Place(line: 1, column: 2), 4), (Place(line: 2, column: 2), 7), (Place(line: 2, column: 6), 11)] {
            #expect(readable.index(of: place, in: screen) == index)
            #expect(readable.place(of: index, in: screen) == place)
        }
        #expect(readable.index(of: Place(line: 0, column: 6), in: screen) == 1)
    }

    @Test func `an empty screen`() {
        let screen = Bench(5, 2).screen
        #expect(ReadableText(screen).text == "\n")
        #expect(ReadableText(screen).index(of: screen.cursorPlace, in: screen) == 0)
    }
}

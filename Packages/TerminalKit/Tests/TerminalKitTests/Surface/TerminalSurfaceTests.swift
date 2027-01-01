import AppKit
import Testing
@testable import TerminalKit

@MainActor
struct TerminalSurfaceTests {
    private static let ground = RGB(red: 20, green: 20, blue: 20)
    private static let orange = RGB(red: 240, green: 100, blue: 40)
    private static let outfit = TerminalSurface.Outfit(
        colors: Colors(text: RGB(red: 230, green: 230, blue: 230), background: ground, cursor: orange, selection: RGB(red: 70, green: 50, blue: 40), palette: Colors.palette(startingWith: [])),
        fontSize: 13, margin: 0
    )

    private let terminal = Terminal()
    private let surface: TerminalSurface

    init() { surface = TerminalSurface(terminal, Self.outfit) }

    private func say(_ words: String) { terminal.feed(Data(words.utf8)) }

    private func give(_ columns: Int, _ rows: Int) {
        surface.setFrameSize(CGSize(width: CGFloat(columns) * surface.metrics.width + 3, height: CGFloat(rows) * surface.metrics.height + 5))
        surface.layoutSubtreeIfNeeded()
    }

    private func settle(_ seconds: Double = 0.25) async throws { try await Task.sleep(for: .seconds(seconds)) }

    /// The colours of the pixels, one row of the picture after the other.
    private func draw() -> (NSBitmapImageRep, (_ x: CGFloat, _ y: CGFloat) -> RGB) {
        surface.update()
        let picture = surface.bitmapImageRepForCachingDisplay(in: surface.bounds)!
        surface.cacheDisplay(in: surface.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / surface.bounds.width
        return (picture, { x, y in
            let color = picture.colorAt(x: Int(x * scale), y: Int(y * scale))!.usingColorSpace(.sRGB)!
            return RGB(red: UInt8((color.redComponent * 255).rounded()), green: UInt8((color.greenComponent * 255).rounded()), blue: UInt8((color.blueComponent * 255).rounded()))
        })
    }

    /// A picture is in the colours of the display it is made for: there and back, a hair is lost.
    private func isNear(_ one: RGB, _ other: RGB) -> Bool {
        zip([one.red, one.green, one.blue], [other.red, other.green, other.blue]).allSatisfy { abs(Int($0) - Int($1)) <= 3 }
    }

    @Test func `the grid follows the view, without a word for every pixel`() async throws {
        var sizes: [[Int]] = []
        terminal.onResize = { sizes.append([$0, $1]) }
        give(40, 10)
        try await settle()
        #expect(sizes == [[40, 10]])
        for width in 0..<200 {
            surface.setFrameSize(CGSize(width: 320 + CGFloat(width), height: 200))
            surface.layoutSubtreeIfNeeded()
        }
        try await settle()
        #expect(sizes.count == 2)
        // A view that has no room yet is not a size.
        surface.setFrameSize(.zero)
        surface.layoutSubtreeIfNeeded()
        try await settle()
        #expect(sizes.count == 2)
    }

    @Test func `the text stays where it is read, and comes back to its end when one types`() async throws {
        give(20, 5)
        try await settle()
        say((0..<100).map { "line \($0)" }.joined(separator: "\r\n"))
        surface.update()
        #expect(surface.visibleLines.contains(99))
        surface.scroller.scroll(to: 10 * surface.metrics.height)
        #expect(surface.visibleLines.lowerBound == 10)
        say("\r\nmore\r\nand more")
        surface.update()
        #expect(surface.visibleLines.lowerBound == 10)
        terminal.type("x")
        surface.update()
        #expect(surface.visibleLines.contains(101))
    }

    @Test func `the text does not move under the eyes when its beginning is forgotten`() async throws {
        give(20, 5)
        try await settle()
        say(String(repeating: "\r\n", count: History.mostLines) + "here")
        surface.update()
        surface.scroller.scroll(to: 9000 * surface.metrics.height)
        let line = surface.visibleLines.lowerBound
        say(String(repeating: "\r\n", count: 500))
        surface.update()
        #expect(surface.visibleLines.lowerBound == line)
    }

    @Test func `lines join from one row to the next`() async throws {
        give(10, 4)
        try await settle()
        say("\(csi)?25l│\r\n│\r\n│\r\n│")
        let (_, pixel) = draw()
        let middle = surface.metrics.width / 2 - 0.25
        let column = stride(from: 0.25, to: 4 * surface.metrics.height, by: 0.5).map { pixel(middle, $0) }
        #expect(Set(column).count == 1)
        #expect(isNear(column[0], Self.outfit.colors.text))
        #expect(isNear(pixel(0.25, 8), Self.ground))
    }

    @Test func `the cursor is only an outline when the keyboard is elsewhere`() async throws {
        give(10, 2)
        try await settle()
        say("ab")
        let (_, pixel) = draw()
        let cell = surface.cursorRectangle
        #expect(cell.minX == 2 * surface.metrics.width)
        #expect(isNear(pixel(cell.minX + 0.25, cell.midY), Self.orange))
        #expect(isNear(pixel(cell.midX, cell.midY), Self.ground))
        say("\(csi)?25l")
        #expect(isNear(draw().1(cell.minX + 0.25, cell.midY), Self.ground))
    }

    @Test func `marked letters have their own ground`() async throws {
        give(10, 2)
        try await settle()
        say("\(csi)?25l   abc")
        terminal.select(Selection(from: Place(line: 0, column: 0), by: .lines, in: terminal.screen))
        let (_, pixel) = draw()
        #expect(isNear(pixel(2, 3), Self.outfit.colors.selection))
        #expect(isNear(pixel(2, surface.metrics.height + 3), Self.ground))
    }

    @Test func `VoiceOver finds a text area`() async throws {
        give(20, 3)
        try await settle()
        say("one\r\ntwo\r\n$ ls")
        #expect(surface.isAccessibilityElement())
        #expect(surface.accessibilityRole() == .textArea)
        #expect(surface.accessibilityValue() as? String == "one\ntwo\n$ ls\n")
        #expect(surface.accessibilitySelectedTextRange() == NSRange(location: 12, length: 0))
        #expect(surface.accessibilityInsertionPointLineNumber() == 2)
        terminal.select(Selection(from: Place(line: 1, column: 0), by: .words, in: terminal.screen))
        #expect(surface.accessibilitySelectedText() == "two")
        #expect(surface.accessibilitySelectedTextRange() == NSRange(location: 4, length: 3))
    }
}

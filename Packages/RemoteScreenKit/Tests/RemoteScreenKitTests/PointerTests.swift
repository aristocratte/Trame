import CoreGraphics
import Foundation
import Testing
@testable import RemoteScreenKit

struct PointerTests {
    private var pointer = Pointer()

    @Test mutating func `where it is, and what is pressed on it`() {
        let reports = pointer.move(toX: 300, y: 7) + pointer.press(.left) + pointer.press(.right) + pointer.move(toX: 301, y: 7) + pointer.release(.left) + pointer.release(.right)
        #expect(reports.map(\.bytes) == [
            [5, 0, 1, 44, 0, 7], [5, 1, 1, 44, 0, 7], [5, 5, 1, 44, 0, 7], [5, 5, 1, 45, 0, 7], [5, 4, 1, 45, 0, 7], [5, 0, 1, 45, 0, 7],
        ])
        #expect(pointer.move(toX: 301, y: 7).isEmpty)
        #expect(pointer.release(.left).isEmpty)
    }

    @Test mutating func `a notch of the wheel is a button pressed and let go`() {
        _ = pointer.press(.left)
        #expect(pointer.scroll(right: 0, down: 1, isSmooth: false).map(\.buttons) == [[.left, .wheelUp], .left])
        #expect(pointer.scroll(right: 0, down: -2, isSmooth: false).map(\.buttons) == [[.left, .wheelDown], .left, [.left, .wheelDown], .left])
        // macOS makes a slow notch a tenth of a line.
        #expect(pointer.scroll(right: -0.1, down: 0, isSmooth: false).map(\.buttons) == [[.left, .wheelRight], .left])
        #expect(pointer.scroll(right: 0, down: 0, isSmooth: false).isEmpty)
    }

    @Test mutating func `a trackpad adds up`() {
        let notches = (0..<20).map { _ in pointer.scroll(right: 0, down: 10, isSmooth: true).count / 2 }
        #expect(notches == [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1])
        // Another direction does not have to make up for the first.
        _ = pointer.scroll(right: 0, down: 30, isSmooth: true)
        #expect(pointer.scroll(right: 0, down: -40, isSmooth: true).first?.buttons == .wheelDown)
        // Thrown hard, it stops all the same.
        #expect(pointer.scroll(right: 0, down: 4000, isSmooth: true).count == 16)
    }

    @Test mutating func `how far it goes, for a machine that only knows a mouse`() {
        _ = pointer.move(toX: 100, y: 100)
        pointer.count(inMoves: true)
        #expect(pointer.move(byX: 3, y: -2).map(\.bytes) == [[5, 0, 0x80, 0x02, 0x7F, 0xFD]])
        #expect(pointer.press(.left).map(\.bytes) == [[5, 1, 0x7F, 0xFF, 0x7F, 0xFF]])
        // Half pixels are not lost.
        #expect(pointer.move(byX: 0.5, y: 0).isEmpty)
        #expect(pointer.move(byX: 0.5, y: 0).map(\.place) == [.by(x: 1, y: 0)])
        #expect(pointer.letGo().map(\.bytes) == [[5, 0, 0x7F, 0xFF, 0x7F, 0xFF]])
        #expect(pointer.letGo().isEmpty)
    }

    @Test func `a line that is late gets the last place, and every press`() {
        let outbox = Outbox()
        func post(_ buttons: PointerButtons, _ x: Int, isMove: Bool) { outbox.post(.pointer(PointerReport(buttons: buttons, place: .at(x: x, y: 0), isMove: isMove))) }
        for x in 0..<50 { post([], x, isMove: true) }
        post(.left, 49, isMove: false)
        for x in 50..<90 { post(.left, x, isMove: true) }
        post([], 89, isMove: false)
        #expect(outbox.takeAll().map(\.bytes) == [[5, 0, 0, 49, 0, 0], [5, 1, 0, 49, 0, 0], [5, 1, 0, 89, 0, 0], [5, 0, 0, 89, 0, 0]])
    }

    @Test func `moves add up on a line that is late`() {
        let outbox = Outbox()
        for _ in 0..<10 { outbox.post(.pointer(PointerReport(buttons: [], place: .by(x: 3, y: -1), isMove: true))) }
        #expect(outbox.takeAll() == [.pointer(PointerReport(buttons: [], place: .by(x: 30, y: -10), isMove: true))])
        #expect(outbox.takeAll().isEmpty)
    }

    /// In a view of 700 × 440 points, on a display with two pixels a point.
    private static let fits: [(picture: CGSize, scale: CGFloat, frame: CGRect)] = [
        // A little more than twice is twice, and sharp.
        (CGSize(width: 690, height: 430), 2, CGRect(x: 5, y: 5, width: 690, height: 430)),
        (CGSize(width: 640, height: 400), 2.1875, CGRect(x: 0, y: 1, width: 700, height: 437.5)),
        (CGSize(width: 1366, height: 768), 1, CGRect(x: 8.5, y: 28, width: 683, height: 384)),
        (CGSize(width: 1920, height: 1080), 0.7291, CGRect(x: 0, y: 23, width: 700, height: 394)),
        (CGSize(width: 720, height: 400), 1.9444, CGRect(x: 0, y: 25.5, width: 700, height: 389)),
        (CGSize(width: 100, height: 400), 2.2, CGRect(x: 295, y: 0, width: 110, height: 440)),
    ]

    @Test(arguments: fits)
    func `the picture is whole and in the middle`(picture: CGSize, scale: CGFloat, frame: CGRect) throws {
        let fit = try #require(Fit(picture: picture, in: CGSize(width: 700, height: 440), pixelsPerPoint: 2))
        #expect(abs(fit.scale - scale) < 0.001)
        #expect(fit.frame == frame)
        #expect(fit.isWhole == (scale == scale.rounded()))
    }

    @Test func `the pixel under the hand, even past the edge`() throws {
        let fit = try #require(Fit(picture: CGSize(width: 1920, height: 1080), in: CGSize(width: 960, height: 640), pixelsPerPoint: 2))
        #expect(fit.frame == CGRect(x: 0, y: 50, width: 960, height: 540))
        #expect(fit.pixel(at: CGPoint(x: 0, y: 50)) == (0, 0))
        #expect(fit.pixel(at: CGPoint(x: 480.25, y: 320.75)) == (960, 541))
        #expect(fit.pixel(at: CGPoint(x: 959.9, y: 589.9)) == (1919, 1079))
        #expect(fit.pixel(at: CGPoint(x: -300, y: 10_000)) == (0, 1079))
    }

    @Test func `no room, no picture`() {
        #expect(Fit(picture: CGSize(width: 640, height: 400), in: .zero, pixelsPerPoint: 2) == nil)
        #expect(Fit(picture: .zero, in: CGSize(width: 640, height: 400), pixelsPerPoint: 2) == nil)
    }
}

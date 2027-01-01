import CoreGraphics
import Testing
@testable import TerminalKit

struct BoxDrawingTests {
    private static let straight = (0x2500...0x257F).compactMap(Unicode.Scalar.init).filter { BoxDrawing.Arms($0) != nil }
    /// Cells of an odd number of pixels too, where nothing falls in the middle.
    private static let cells: [(CGRect, stroke: CGFloat, pixel: CGFloat)] = [
        (CGRect(x: 0, y: 0, width: 8, height: 17), 1, 0.5), (CGRect(x: 7.5, y: 31, width: 7.5, height: 15.5), 1, 0.5), (CGRect(x: 21, y: 0, width: 7, height: 15), 1, 1),
        (CGRect(x: 0, y: 0, width: 14.5, height: 31), 2, 0.5),
    ]

    /// `DOWN LIGHT AND RIGHT HEAVY`: the name says which side has which weight.
    @Test(arguments: straight)
    func `the sides of a line are those of its name`(letter: Unicode.Scalar) throws {
        let name = try #require(letter.properties.name)
        let weights: [String: BoxDrawing.Weight] = ["LIGHT": .light, "SINGLE": .light, "HEAVY": .heavy, "DOUBLE": .double]
        let sides = ["UP": [0], "RIGHT": [1], "DOWN": [2], "LEFT": [3], "VERTICAL": [0, 2], "HORIZONTAL": [1, 3]]
        var expected = [BoxDrawing.Weight](repeating: .none, count: 4)
        let words = name.split(separator: " ").map(String.init)
        let common = words.compactMap { weights[$0] }.count == 1 ? words.compactMap { weights[$0] }.first : nil
        for part in name.components(separatedBy: " AND ") {
            let words = part.split(separator: " ").map(String.init)
            for side in words.flatMap({ sides[$0] ?? [] }) { expected[side] = common ?? words.compactMap { weights[$0] }.first ?? .none }
        }
        let arms = try #require(BoxDrawing.Arms(letter))
        #expect([arms.up, arms.right, arms.down, arms.left] == expected)
    }

    @Test(arguments: straight)
    func `a line touches the edges of its sides, in one piece, on whole pixels`(letter: Unicode.Scalar) throws {
        let arms = try #require(BoxDrawing.Arms(letter))
        for (cell, stroke, pixel) in Self.cells {
            let strokes = BoxDrawing(cell: cell, stroke: stroke, pixel: pixel).strokes(of: arms)
            for stroke in strokes {
                #expect(cell.contains(stroke))
                for edge in [stroke.minX, stroke.maxX, stroke.minY, stroke.maxY] { #expect((edge / pixel).rounded() == edge / pixel) }
            }
            #expect(strokes.contains { $0.minY == cell.minY && $0.height > $0.width } == (arms.up != .none))
            #expect(strokes.contains { $0.maxY == cell.maxY && $0.height > $0.width } == (arms.down != .none))
            #expect(strokes.contains { $0.minX == cell.minX && $0.width > stroke } == (arms.left != .none))
            #expect(strokes.contains { $0.maxX == cell.maxX && $0.width > stroke } == (arms.right != .none))
            // A double line has room between its two halves, but no loose end.
            if ![arms.up, arms.right, arms.down, arms.left].contains(.double) { #expect(isOnePiece(strokes)) }
        }
    }

    private func isOnePiece(_ strokes: [CGRect]) -> Bool {
        guard var reached = strokes.first.map({ [$0] }) else { return false }
        var rest = Array(strokes.dropFirst())
        while let next = rest.firstIndex(where: { stroke in reached.contains { $0.insetBy(dx: -0.01, dy: -0.01).intersects(stroke) } }) { reached.append(rest.remove(at: next)) }
        return rest.isEmpty
    }

    @Test func `every letter of the two sets has a shape inside its cell`() {
        let cell = CGRect(x: 0, y: 0, width: 8, height: 17)
        for value in [0x2500...0x259F, 0x23BA...0x23BD, 0x2801...0x28FF].joined() {
            guard let shape = Unicode.Scalar(value).flatMap({ Shape($0, in: cell, stroke: 1, pixel: 0.5) }) else {
                Issue.record("nothing for \(String(value, radix: 16))")
                continue
            }
            switch shape {
            case .rectangles(let rectangles): #expect(!rectangles.isEmpty && rectangles.allSatisfy { cell.contains($0) && !$0.isEmpty })
            case .shade(let share): #expect(0.2...0.8 ~= share)
            case .path(let path): #expect(cell.insetBy(dx: -1, dy: -1).contains(path.boundingBox))
            }
        }
        #expect(Shape("a", in: cell, stroke: 1, pixel: 0.5) == nil)
    }
}

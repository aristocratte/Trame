import CoreGraphics

/// A letter that is a drawing: it has to fill its cell to the pixel, which no font does at every height of line.
enum Shape {
    /// Filled as they are.
    case rectangles([CGRect])
    /// The whole cell, in a tint between the ground and the ink.
    case shade(Double)
    /// Lines that turn or slant.
    case path(CGPath)
}

extension Shape {
    /// `nil` for a letter that the font draws.
    init?(_ letter: Unicode.Scalar, in cell: CGRect, stroke: CGFloat, pixel: CGFloat) {
        let box = BoxDrawing(cell: cell, stroke: stroke, pixel: pixel)
        switch letter.value {
        case 0x2500...0x257F:
            if let arms = BoxDrawing.Arms(letter) {
                self = .rectangles(box.strokes(of: arms))
            } else if let dashes = BoxDrawing.Dashes(letter) {
                self = .rectangles(box.strokes(of: dashes))
            } else {
                self = .path(box.path(of: letter))
            }
        case 0x2580...0x259F: self.init(block: letter, cell, pixel)
        case 0x23BA...0x23BD:
            // The lines 1, 3, 7 and 9 of the ten a VT100 draws in a cell.
            let share = [0, 0.25, 0.75, 1][Int(letter.value - 0x23BA)]
            let top = ((cell.height - stroke) * share / pixel).rounded() * pixel
            self = .rectangles([CGRect(x: cell.minX, y: cell.minY + top, width: cell.width, height: stroke)])
        case 0x2800...0x28FF: self = .rectangles(Self.dots(letter, cell, pixel))
        default: return nil
        }
    }

    /// Halves, eighths, quarters and shades, where graphs and progress bars come from.
    private init?(block letter: Unicode.Scalar, _ cell: CGRect, _ pixel: CGFloat) {
        func part(_ x: ClosedRange<CGFloat>, _ y: ClosedRange<CGFloat>) -> CGRect {
            func snap(_ share: CGFloat, _ length: CGFloat) -> CGFloat { (length * share / pixel).rounded() * pixel }
            let (left, right) = (snap(x.lowerBound, cell.width), snap(x.upperBound, cell.width))
            let (top, bottom) = (snap(y.lowerBound, cell.height), snap(y.upperBound, cell.height))
            return CGRect(x: cell.minX + left, y: cell.minY + top, width: right - left, height: bottom - top)
        }
        switch letter.value {
        case 0x2580: self = .rectangles([part(0...1, 0...0.5)])
        case 0x2581...0x2588: self = .rectangles([part(0...1, 1 - CGFloat(letter.value - 0x2580) / 8...1)])
        case 0x2589...0x258F: self = .rectangles([part(0...CGFloat(0x2590 - letter.value) / 8, 0...1)])
        case 0x2590: self = .rectangles([part(0.5...1, 0...1)])
        case 0x2591...0x2593: self = .shade(Double(letter.value - 0x2590) / 4)
        case 0x2594: self = .rectangles([part(0...1, 0...0.125)])
        case 0x2595: self = .rectangles([part(0.875...1, 0...1)])
        case 0x2596...0x259F:
            let quarters = [part(0...0.5, 0...0.5), part(0.5...1, 0...0.5), part(0...0.5, 0.5...1), part(0.5...1, 0.5...1)]
            // Upper left, upper right, lower left, lower right.
            let names = ["  x ", "   x", "x   ", "x xx", "x  x", "xxx ", "xx x", " x  ", " xx ", " xxx"]
            self = .rectangles(zip(quarters, names[Int(letter.value - 0x2596)]).filter { $1 == "x" }.map(\.0))
        default: return nil
        }
    }

    /// Braille, that draws the finest graphs: two columns of four dots, evenly spread from one cell to the next.
    private static func dots(_ letter: Unicode.Scalar, _ cell: CGRect, _ pixel: CGFloat) -> [CGRect] {
        let places = [(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2), (0, 3), (1, 3)]
        let (column, row) = (cell.width / 2, cell.height / 4)
        let side = max((min(column, row) * 0.5 / pixel).rounded(), 1) * pixel
        return places.enumerated().filter { letter.value & 1 << $0.offset != 0 }.map { _, place in
            func snap(_ middle: CGFloat) -> CGFloat { ((middle - side / 2) / pixel).rounded() * pixel }
            return CGRect(x: cell.minX + snap((CGFloat(place.0) + 0.5) * column), y: cell.minY + snap((CGFloat(place.1) + 0.5) * row), width: side, height: side)
        }
    }
}

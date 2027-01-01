import CoreGraphics

/// The lines of a frame (U+2500 to U+257F), drawn here rather than by the font: they fill their cell, so they join whatever its height.
struct BoxDrawing {
    /// What leaves the middle of the cell for each of its sides.
    struct Arms: Equatable {
        var up, right, down, left: Weight
    }

    enum Weight: Int {
        case none, light, heavy, double
    }

    let cell: CGRect
    /// The thickness of a light line. A heavy one is twice as thick, a double one is two light ones.
    let stroke: CGFloat
    let pixel: CGFloat

    /// Straight lines, as rectangles that need no smoothing.
    func strokes(of arms: Arms) -> [CGRect] {
        let across = Axis(length: cell.width, stroke: stroke, pixel: pixel)
        let down = Axis(length: cell.height, stroke: stroke, pixel: pixel)
        var strokes: [CGRect] = []
        for (from, to, lines) in across.arms(before: arms.left, after: arms.right, crossedBy: (arms.up, arms.down), on: down) {
            strokes.append(CGRect(x: cell.minX + from, y: cell.minY + lines.lowerBound, width: to - from, height: lines.upperBound - lines.lowerBound))
        }
        for (from, to, lines) in down.arms(before: arms.up, after: arms.down, crossedBy: (arms.left, arms.right), on: across) {
            strokes.append(CGRect(x: cell.minX + lines.lowerBound, y: cell.minY + from, width: lines.upperBound - lines.lowerBound, height: to - from))
        }
        return strokes
    }

    /// One direction of the cell, and where lines of each weight stand across it.
    private struct Axis {
        let length: CGFloat
        let stroke: CGFloat
        let pixel: CGFloat

        typealias Piece = (from: CGFloat, to: CGFloat, lines: Range<CGFloat>)

        /// Where two arms meet when nothing crosses them.
        var middle: CGFloat { (length / 2 / pixel).rounded(.down) * pixel }

        func band(_ weight: Weight) -> Range<CGFloat> {
            let thickness = stroke * CGFloat(weight.rawValue)
            let start = ((length - thickness) / 2 / pixel).rounded(.down) * pixel
            return start..<start + thickness
        }

        /// The two arms along this direction. `crossing` holds the ones that cross them, first the one on the side of zero.
        func arms(before: Weight, after: Weight, crossedBy crossing: (Weight, Weight), on other: Axis) -> [Piece] {
            pieces(after, opposite: before, crossing, other).map { (start(after, before, crossing, line: $0), length, $1) }
                + pieces(before, opposite: after, crossing, other).map { (0, end(before, after, crossing, line: $0), $1) }
        }

        private enum LineOfDouble { case only, first, second }

        private func pieces(_ weight: Weight, opposite: Weight, _ crossing: (Weight, Weight), _ other: Axis) -> [(LineOfDouble, Range<CGFloat>)] {
            let band = other.band(weight)
            return switch weight {
            case .none: []
            case .light, .heavy: [(.only, band)]
            case .double: [(.first, band.lowerBound..<band.lowerBound + stroke), (.second, band.upperBound - stroke..<band.upperBound)]
            }
        }

        private func start(_ weight: Weight, _ opposite: Weight, _ crossing: (Weight, Weight), line: LineOfDouble) -> CGFloat {
            guard let (band, reaches) = meeting(opposite, crossing, line) else { return middle }
            return reaches ? band.lowerBound : band.upperBound - stroke
        }

        private func end(_ weight: Weight, _ opposite: Weight, _ crossing: (Weight, Weight), line: LineOfDouble) -> CGFloat {
            guard let (band, reaches) = meeting(opposite, crossing, line) else { return middle }
            return reaches ? band.upperBound : band.lowerBound + stroke
        }

        /// What an arm meets in the middle, and whether it goes to its far side or stops at its near one.
        private func meeting(_ opposite: Weight, _ crossing: (Weight, Weight), _ line: LineOfDouble) -> (Range<CGFloat>, reaches: Bool)? {
            let heaviest = crossing.0.rawValue >= crossing.1.rawValue ? crossing.0 : crossing.1
            guard heaviest != .none else { return nil }
            let reaches = switch line {
            // A line alone stops at a double one that goes past it, as in ╟. It closes one that ends there, as in ╓.
            case .only: heaviest != .double || crossing.0 == .none || crossing.1 == .none || opposite != .none
            // Each line of a double one turns with its own side, as in ╔ and ╠.
            case .first: heaviest != .double || crossing.0 == .none
            case .second: heaviest != .double || crossing.1 == .none
            }
            return (band(heaviest), reaches)
        }
    }
}

extension BoxDrawing.Arms {
    /// `nil` for the dashed, round and slanted ones.
    init?(_ letter: Unicode.Scalar) {
        guard 0x2500...0x257F ~= letter.value else { return nil }
        let place = Int(letter.value - 0x2500) * 4
        let sides = Self.all[place..<place + 4].map { BoxDrawing.Weight(rawValue: Int($0) - 0x30) }
        guard let up = sides[0], let right = sides[1], let down = sides[2], let left = sides[3] else { return nil }
        self.init(up: up, right: right, down: down, left: left)
    }

    /// Up, right, down and left for each one, as their names say in Unicode.
    private static let all = Array("""
        0101020210102020????????????????????????????????0110021001200220\
        0011001200210022110012002100220010011002200120021110121021101120\
        2120221012202220101110122011102120212012102220220111011202110212\
        0121012202210222110111021201120221012102220122021111111212111212\
        211111212121211222111122122122121222212222212222????????????????\
        0303303003100130033000130031003313003100330010033001300313103130\
        3330101330313033031301310333130331013303131331313333????????????\
        ????????????????000110000100001000022000020000200201102001022010
        """.utf8)
}

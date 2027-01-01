import CoreGraphics

extension BoxDrawing {
    /// A line cut in equal parts, with as much room on each side of the cell: the next one goes on.
    struct Dashes: Equatable {
        var count: Int
        var weight: Weight
        var isVertical: Bool

        init?(_ letter: Unicode.Scalar) {
            switch letter.value {
            case 0x2504...0x250B: count = letter.value < 0x2508 ? 3 : 4
            case 0x254C...0x254F: count = 2
            default: return nil
            }
            weight = letter.value % 2 == 0 ? .light : .heavy
            isVertical = letter.value & 2 != 0
        }
    }

    func strokes(of dashes: Dashes) -> [CGRect] {
        let line = strokes(of: Arms(
            up: dashes.isVertical ? dashes.weight : .none, right: dashes.isVertical ? .none : dashes.weight,
            down: dashes.isVertical ? dashes.weight : .none, left: dashes.isVertical ? .none : dashes.weight
        )).reduce(CGRect.null) { $0.union($1) }
        let length = (dashes.isVertical ? cell.height : cell.width) / CGFloat(dashes.count)
        let gap = max((length * 0.3 / 2 / pixel).rounded(), 1) * pixel
        return (0..<dashes.count).map { index in
            func snap(_ place: CGFloat) -> CGFloat { (place / pixel).rounded() * pixel }
            let (from, to) = (snap(length * CGFloat(index)) + gap, snap(length * CGFloat(index + 1)) - gap)
            return dashes.isVertical
                ? CGRect(x: line.minX, y: cell.minY + from, width: line.width, height: max(to - from, pixel))
                : CGRect(x: cell.minX + from, y: line.minY, width: max(to - from, pixel), height: line.height)
        }
    }

    /// The four round corners and the three slanted lines, as outlines to fill.
    func path(of letter: Unicode.Scalar) -> CGPath {
        let path = CGMutablePath()
        let vertical = strokes(of: Arms(up: .light, right: .none, down: .light, left: .none)).reduce(CGRect.null) { $0.union($1) }
        let horizontal = strokes(of: Arms(up: .none, right: .light, down: .none, left: .light)).reduce(CGRect.null) { $0.union($1) }
        let middle = CGPoint(x: vertical.midX, y: horizontal.midY)

        switch letter.value {
        case 0x256D...0x2570:
            // Down and right, down and left, up and left, up and right.
            let (goesDown, goesRight) = (letter.value <= 0x256E, letter.value == 0x256D || letter.value == 0x2570)
            let side = CGPoint(x: goesRight ? cell.maxX : cell.minX, y: middle.y)
            let end = CGPoint(x: middle.x, y: goesDown ? cell.maxY : cell.minY)
            let radius = min(abs(side.x - middle.x), abs(end.y - middle.y))
            path.move(to: end)
            path.addArc(tangent1End: middle, tangent2End: side, radius: radius)
            path.addLine(to: side)
        default:
            if letter.value != 0x2572 {
                path.move(to: CGPoint(x: cell.minX, y: cell.maxY))
                path.addLine(to: CGPoint(x: cell.maxX, y: cell.minY))
            }
            if letter.value != 0x2571 {
                path.move(to: CGPoint(x: cell.minX, y: cell.minY))
                path.addLine(to: CGPoint(x: cell.maxX, y: cell.maxY))
            }
        }
        return path.copy(strokingWithWidth: stroke, lineCap: .butt, lineJoin: .miter, miterLimit: 4)
    }
}

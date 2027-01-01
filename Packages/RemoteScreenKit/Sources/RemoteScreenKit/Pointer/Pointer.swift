/// Turns what the hand does with the pointer into what the machine is told, and knows which buttons are down over there.
struct Pointer {
    private var buttons: PointerButtons = []
    private var place = PointerReport.Place.at(x: 0, y: 0)
    private var wheel = Wheel()
    /// What is left of a motion once whole pixels were told.
    private var rest = (x: 0.0, y: 0.0)

    /// The pointer is on a pixel of the picture.
    mutating func move(toX x: Int, y: Int) -> [PointerReport] {
        guard place != .at(x: x, y: y) else { return [] }
        place = .at(x: x, y: y)
        return [report(isMove: true)]
    }

    /// The mouse went that far, for a machine that knows nothing else.
    mutating func move(byX x: Double, y: Double) -> [PointerReport] {
        rest = (rest.x + x, rest.y + y)
        let whole = (x: rest.x.rounded(.towardZero), y: rest.y.rounded(.towardZero))
        guard whole != (0, 0) else { return [] }
        rest = (rest.x - whole.x, rest.y - whole.y)
        return [PointerReport(buttons: buttons, place: .by(x: Int(whole.x), y: Int(whole.y)), isMove: true)]
    }

    mutating func press(_ button: PointerButtons) -> [PointerReport] {
        guard buttons.insert(button).inserted else { return [] }
        return [report()]
    }

    mutating func release(_ button: PointerButtons) -> [PointerReport] {
        guard buttons.remove(button) != nil else { return [] }
        return [report()]
    }

    /// The content goes `right` and `down` by that much. `isSmooth` for a trackpad, which counts in points; a wheel counts in notches.
    mutating func scroll(right: Double, down: Double, isSmooth: Bool) -> [PointerReport] {
        wheel.turn(right: right, down: down, isSmooth: isSmooth).flatMap { notch in
            [notch, []].map { PointerReport(buttons: buttons.union($0), place: place, isMove: false) }
        }
    }

    mutating func letGo() -> [PointerReport] {
        guard !buttons.isEmpty else { return [] }
        buttons = []
        return [report()]
    }

    /// From now on the machine wants to know where the pointer is, or how far it goes.
    mutating func count(inMoves: Bool) {
        rest = (0, 0)
        switch place {
        case .at where inMoves: place = .by(x: 0, y: 0)
        case .by where !inMoves: place = .at(x: 0, y: 0)
        default: break
        }
    }

    private func report(isMove: Bool = false) -> PointerReport { PointerReport(buttons: buttons, place: place, isMove: isMove) }
}

/// Counts what is scrolled into the notches of a wheel, all that a machine understands.
private struct Wheel {
    /// About three lines of text, which is what a machine makes of a notch.
    private static let pointsPerNotch = 40.0
    /// A trackpad can be thrown: the machine would go on long after the hand has stopped.
    private static let mostAtOnce = 8

    private var rest = (x: 0.0, y: 0.0)

    mutating func turn(right: Double, down: Double, isSmooth: Bool) -> [PointerButtons] {
        let count = isSmooth ? Self.smoothNotches : Self.notches
        let (across, along) = (count(right, &rest.x), count(down, &rest.y))
        return Array(repeating: along > 0 ? .wheelUp : .wheelDown, count: abs(along)) + Array(repeating: across > 0 ? .wheelLeft : .wheelRight, count: abs(across))
    }

    /// Points add up from one event to the next. Another direction starts from nothing.
    private static func smoothNotches(_ points: Double, _ rest: inout Double) -> Int {
        rest = rest * points < 0 ? points : rest + points
        let whole = (rest / pointsPerNotch).rounded(.towardZero)
        rest -= whole * pointsPerNotch
        return bounded(whole)
    }

    /// macOS says a tenth of a line for a notch turned slowly, and it is one all the same.
    private static func notches(_ lines: Double, _ rest: inout Double) -> Int {
        lines == 0 ? 0 : bounded(lines < 0 ? min(lines.rounded(), -1) : max(lines.rounded(), 1))
    }

    private static func bounded(_ notches: Double) -> Int { Int(min(max(notches, -Double(mostAtOnce)), Double(mostAtOnce))) }
}

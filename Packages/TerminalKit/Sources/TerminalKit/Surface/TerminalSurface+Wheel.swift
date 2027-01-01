import AppKit

/// Where the wheel goes, from the moment two fingers touch the trackpad to the end of their momentum.
struct Wheel {
    enum Purpose {
        case history
        /// A full-screen program that knows nothing of the mouse: `less`, `man`.
        case arrows
        case reports
    }

    var purpose = Purpose.history
    /// Less than a line, kept for the next event.
    private var rest: CGFloat = 0

    init(_ purpose: Purpose = .history) { self.purpose = purpose }

    /// How many steps to take now, up when positive.
    mutating func steps(_ distance: CGFloat, each step: CGFloat) -> Int {
        // Turning back starts afresh.
        if distance * rest < 0 { rest = 0 }
        rest += distance
        let steps = (rest / step).rounded(.towardZero)
        rest -= steps * step
        return Int(steps)
    }
}

extension TerminalSurface {
    override func scrollWheel(with event: NSEvent) {
        // Fingers that began in `less` and still roll once it is closed are not for the history.
        let isGesture = !event.phase.isEmpty || !event.momentumPhase.isEmpty
        if event.phase == .mayBegin || event.phase == .began || (!isGesture && purpose(of: event) != wheel.purpose) { wheel = Wheel(purpose(of: event)) }

        switch wheel.purpose {
        case .history:
            // Without a history, the page around may have some use for it.
            guard scroller.lastOffset > 0 else { return super.scrollWheel(with: event) }
            // The momentum comes as events too, shorter and shorter.
            scroller.scroll(to: scroller.offset - lines(event) * (event.hasPreciseScrollingDeltas ? 1 : 3) * metrics.height)
            scroller.flashScrollers()
        case .arrows:
            guard screen.isOnOtherPage else { return }
            let steps = wheel.steps(lines(event) * (event.hasPreciseScrollingDeltas ? 1 : 3), each: 1)
            terminal.press(steps > 0 ? .up : .down, times: min(abs(steps), screen.size.rows))
        case .reports:
            // Programs move by three lines or so at each step.
            let steps = wheel.steps(lines(event), each: event.hasPreciseScrollingDeltas ? 3 : 1)
            for _ in 0..<min(abs(steps), 10) { terminal.report(report(.press(steps > 0 ? .wheelUp : .wheelDown), event)) }
        }
    }

    private func lines(_ event: NSEvent) -> CGFloat {
        event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / metrics.height : event.scrollingDeltaY.rounded(.awayFromZero)
    }

    private func purpose(of event: NSEvent) -> Wheel.Purpose {
        if screen.modes.mouse != .none, screen.modes.mouse != .presses, !event.modifierFlags.contains(.shift) { return .reports }
        return screen.isOnOtherPage && screen.modes.wheelMovesCursor ? .arrows : .history
    }
}

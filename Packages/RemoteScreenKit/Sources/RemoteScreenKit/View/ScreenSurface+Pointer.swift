import AppKit

extension ScreenSurface {
    override func mouseMoved(with event: NSEvent) { move(event) }
    override func mouseDragged(with event: NSEvent) { move(event) }
    override func rightMouseDragged(with event: NSEvent) { move(event) }
    override func otherMouseDragged(with event: NSEvent) { move(event) }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        press(.left, event)
        if screen.mayHoldPointer, screen.hands?.wantsMoves == true { keepPointer(true) }
    }

    override func mouseUp(with event: NSEvent) { release(.left, event) }
    override func rightMouseDown(with event: NSEvent) { press(.right, event) }
    override func rightMouseUp(with event: NSEvent) { release(.right, event) }
    override func otherMouseDown(with event: NSEvent) { event.sideButton.map { press($0, event) } }
    override func otherMouseUp(with event: NSEvent) { event.sideButton.map { release($0, event) } }

    override func scrollWheel(with event: NSEvent) {
        point(event)
        // With shift held, macOS turns a wheel sideways by itself. The machine is told of shift, and does what it wants with it.
        let isTurned = event.modifierFlags.contains(.shift) && !event.hasPreciseScrollingDeltas && event.scrollingDeltaY == 0
        let (right, down) = isTurned ? (0, event.scrollingDeltaX) : (event.scrollingDeltaX, event.scrollingDeltaY)
        screen.hands?.scroll(right: right, down: down, isSmooth: event.hasPreciseScrollingDeltas)
        // A window at the back can be scrolled, and never hears that ⌥ was let go.
        if window?.isKeyWindow != true { screen.hands?.letGo() }
    }

    /// Told how far a mouse goes, the machine moves a pointer of its own. That one is no longer stopped by the edges of this display if the one of this Mac stays still, out of sight.
    func keepPointer(_ isKept: Bool) {
        guard screen.holdsPointer != isKept else { return }
        screen.holdsPointer = isKept
        CGAssociateMouseAndMouseCursorPosition(isKept ? 0 : 1)
        if isKept { NSCursor.hide() } else { NSCursor.unhide() }
    }

    private func press(_ button: PointerButtons, _ event: NSEvent) {
        point(event)
        screen.hands?.press(button)
    }

    private func release(_ button: PointerButtons, _ event: NSEvent) {
        point(event)
        screen.hands?.release(button)
    }

    private func move(_ event: NSEvent) {
        point(event)
        guard let hands = screen.hands, hands.wantsMoves, let fit else { return }
        // As far on the picture as on the display.
        let pixels = fit.picture.width / fit.frame.width
        hands.move(byX: event.deltaX * pixels, y: event.deltaY * pixels)
    }

    /// Tells where the pointer is, to a machine that wants to know.
    private func point(_ event: NSEvent) {
        follow(event)
        if let hands = screen.hands, !hands.wantsMoves, let fit { hands.move(to: fit.pixel(at: convert(event.locationInWindow, from: nil))) }
    }
}

extension NSEvent {
    fileprivate var sideButton: PointerButtons? { [2: .middle, 3: .back][buttonNumber] }
}

import AppKit
import Observation

/// When the surface last looked at the terminal, and what it saw.
struct Updating {
    var last = 0.0
    var isComing = false
    /// The text moves by itself: the scroller has nothing to say about it.
    var isFollowingText = false
    var typings = 0
    var findings = 0
    var isSearched = false
    /// Since when a program asks to wait for the end of its drawing.
    var heldSince: Double?
}

/// When to draw, and what.
extension TerminalSurface {
    /// Hears once that the terminal has changed. It may change a thousand times before it is looked at.
    func watch() {
        withObservationTracking { _ = terminal.revision } onChange: { [weak self] in
            MainActor.assumeIsolated { self?.updateSoon() }
        }
    }

    /// Once for each image of the display at most, and at once after a rest: a letter that is typed does not wait.
    func updateSoon() {
        guard !updating.isComing else { return }
        updating.isComing = true
        let wait = updating.last + 1 / Double(window?.screen?.maximumFramesPerSecond ?? 60) - now
        Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let self else { return }
            updating.isComing = false
            watch()
            if isHeld { updateSoon() } else { update() }
        }
    }

    /// The program is in the middle of a drawing. One that forgets to say it is done is not waited for.
    private var isHeld: Bool {
        guard screen.modes.holdsDrawing else {
            updating.heldSince = nil
            return false
        }
        updating.last = now
        let start = updating.heldSince ?? now
        updating.heldSince = start
        return now - start < 0.5
    }

    func update() {
        updating.last = now
        // Once the search is over, the keyboard comes back.
        if updating.isSearched, terminal.search == nil { window?.makeFirstResponder(self) }
        updating.isSearched = terminal.search != nil
        followText()
        keepCursorLitWhileItMoves()
        let picture = picture()
        if let lines = picture.changes(since: shown) {
            for line in lines { setNeedsDisplay(rectangle(ofLine: line)) }
        } else {
            needsDisplay = true
        }
        if shown?.frame.isMouseTaken != picture.frame.isMouseTaken { window?.invalidateCursorRects(for: self) }
        shown = picture
        tellAccessibility(at: now)
    }

    func hasScrolled() {
        if !updating.isFollowingText { update() }
    }

    /// Stays at the end of the text when it was there, or on the lines being read when it was not.
    private func followText() {
        updating.isFollowingText = true
        defer { updating.isFollowingText = false }
        let isAtEnd = scroller.isAtEnd || updating.typings != terminal.typings
        updating.typings = terminal.typings
        let first = screen.numbers.lowerBound
        let forgotten = CGFloat(first - (shown?.firstNumber ?? first)) * metrics.height
        scroller.setLength(CGFloat(screen.numbers.count - screen.size.rows) * metrics.height + bounds.height)
        if updating.findings != terminal.findings, let found = terminal.selection?.range.lowerBound {
            updating.findings = terminal.findings
            // In the middle, unless it can be seen already.
            let row = rectangle(ofLine: found.line)
            if row.minY < outfit.margin || row.maxY > bounds.height - outfit.margin { scroller.scroll(to: scroller.offset + row.midY - bounds.height / 2) }
        } else if isAtEnd { scroller.scroll(to: scroller.lastOffset) } else if forgotten > 0 { scroller.scroll(to: scroller.offset - forgotten) }
    }

    private func picture() -> Picture {
        let (screen, cursor) = (screen, cursorMark)
        let rows = visibleLines.map { number in
            let hasCursor = number == screen.cursorPlace.line
            return Picture.Row(
                number: number, stamp: screen[number].stamp, marked: markedColumns(ofLine: number),
                cursor: hasCursor ? cursor : nil, composed: hasCursor && !composition.isEmpty ? composition.text : nil
            )
        }
        let frame = Picture.Frame(offset: offset, size: screen.size, isReversed: screen.modes.reversesColors, isMouseTaken: screen.modes.mouse != .none)
        return Picture(frame: frame, rows: rows, firstNumber: screen.numbers.lowerBound)
    }
}

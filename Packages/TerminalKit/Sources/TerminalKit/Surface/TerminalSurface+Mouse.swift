import AppKit

/// From a button that goes down to the moment it comes up.
struct MouseDrag {
    /// Whom it is for: the person who marks a text, or the program that asked for the mouse.
    enum Purpose: Equatable {
        case marking
        case program(MouseReport.Button)
    }

    let purpose: Purpose
    /// The cell last told to the program.
    var cell: Place?
    /// Beyond the top or the bottom of the view, the text comes to the mouse.
    var pull: Task<Void, Never>?
}

extension TerminalSurface {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.modifierFlags.contains(.command), let link = screen.link(at: place(at: event.locationInWindow, .words)) {
            NSWorkspace.shared.open(link)
            return
        }
        guard !isForProgram(event) else { return press(.left, event) }
        drag = MouseDrag(purpose: .marking)
        if event.modifierFlags.contains(.shift), terminal.hasSelection { return mark(to: event.locationInWindow) }
        let grain: Selection.Grain = [1: .letters, 2: .words][event.clickCount] ?? .lines
        terminal.select(Selection(from: place(at: event.locationInWindow, grain), by: grain, in: screen))
    }

    override func mouseDragged(with event: NSEvent) { move(event) }
    override func mouseUp(with event: NSEvent) { release(event) }

    override func rightMouseDown(with event: NSEvent) {
        guard isForProgram(event) else { return super.rightMouseDown(with: event) }
        press(.right, event)
    }

    override func rightMouseDragged(with event: NSEvent) { move(event) }
    override func rightMouseUp(with event: NSEvent) { release(event) }

    override func otherMouseDown(with event: NSEvent) {
        guard isForProgram(event), event.buttonNumber == 2 else { return super.otherMouseDown(with: event) }
        press(.middle, event)
    }

    override func otherMouseDragged(with event: NSEvent) { move(event) }
    override func otherMouseUp(with event: NSEvent) { release(event) }

    override func mouseMoved(with event: NSEvent) {
        guard drag == nil, screen.modes.mouse == .moves else { return }
        terminal.report(report(.move(nil), event))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: screen.modes.mouse == .none ? .iBeam : .arrow) }
}

// For the program.
extension TerminalSurface {
    /// Shift or option keep the mouse for marking.
    private func isForProgram(_ event: NSEvent) -> Bool {
        screen.modes.mouse != .none && event.modifierFlags.isDisjoint(with: [.shift, .option])
    }

    private func press(_ button: MouseReport.Button, _ event: NSEvent) {
        window?.makeFirstResponder(self)
        drag = MouseDrag(purpose: .program(button), cell: cell(at: event.locationInWindow))
        terminal.report(report(.press(button), event))
    }

    func report(_ what: MouseReport.Event, _ event: NSEvent) -> MouseReport {
        let cell = cell(at: event.locationInWindow)
        return MouseReport(event: what, column: cell.column, row: cell.line - screen.firstNumberOfPage, modifiers: KeyModifiers(event.modifierFlags))
    }

    /// Which letter is under a point, among those of the page.
    private func cell(at point: NSPoint) -> Place {
        var place = place(at: point, .words)
        place.line = max(place.line, screen.firstNumberOfPage)
        return place
    }
}

// For marking.
extension TerminalSurface {
    /// - Parameter grain: between two letters, the nearest border counts. For a word, what is under the point does.
    func place(at point: NSPoint, _ grain: Selection.Grain) -> Place {
        let point = convert(point, from: nil)
        let column = (point.x - outfit.margin) / metrics.width
        let line = Int(((point.y - outfit.margin + offset) / metrics.height).rounded(.down))
        let numbers = screen.numbers
        return Place(
            line: min(max(numbers.lowerBound + line, numbers.lowerBound), numbers.upperBound - 1),
            column: min(max(Int(grain == .letters ? column.rounded() : column.rounded(.down)), 0), grain == .letters ? screen.size.columns : screen.size.columns - 1)
        )
    }

    private func mark(to point: NSPoint) {
        guard var selection = terminal.selection else { return }
        selection.extend(to: place(at: point, selection.grain), in: screen)
        terminal.select(selection)
    }

    private func move(_ event: NSEvent) {
        guard let drag else { return }
        switch drag.purpose {
        case .program(let button):
            let cell = cell(at: event.locationInWindow)
            guard cell != drag.cell else { return }
            self.drag?.cell = cell
            terminal.report(report(.move(button), event))
        case .marking:
            mark(to: event.locationInWindow)
            pull(toward: event.locationInWindow)
        }
    }

    /// The further out, the faster.
    private func pull(toward point: NSPoint) {
        drag?.pull?.cancel()
        let place = convert(point, from: nil)
        let beyond = place.y < 0 ? place.y : max(place.y - bounds.height, 0)
        guard beyond != 0 else { return }
        drag?.pull = Task { [weak self] in
            while (try? await Task.sleep(for: .milliseconds(16))) != nil {
                guard let self, drag != nil else { return }
                scroller.scroll(to: scroller.offset + beyond * 0.4)
                mark(to: point)
            }
        }
    }

    private func release(_ event: NSEvent) {
        if case .program(let button) = drag?.purpose { terminal.report(report(.release(button), event)) }
        drag?.pull?.cancel()
        drag = nil
    }
}

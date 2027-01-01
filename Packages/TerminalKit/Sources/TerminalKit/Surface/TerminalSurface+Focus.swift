import AppKit

/// Whether what is typed comes here.
struct Focus {
    /// The window gives its keys to this view, when it has them itself.
    var isFirstResponder = false
    var isHere = false
    /// Turns the cursor on and off.
    var blinking: Task<Void, Never>?
    /// Where the cursor was when it was last looked at.
    var cursorPlace: Place?
}

extension TerminalSurface {
    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        focus.isFirstResponder = true
        focusChanged()
        return true
    }

    override func resignFirstResponder() -> Bool {
        focus.isFirstResponder = false
        if !composition.isEmpty {
            composition = Composition()
            inputContext?.discardMarkedText()
        }
        focusChanged()
        return true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
            if let window { NotificationCenter.default.addObserver(self, selector: #selector(focusChanged), name: name, object: window) }
        }
        focus.isFirstResponder = window != nil && window?.firstResponder === self
        focusChanged()
        needsLayout = true
    }

    @objc private func focusChanged() {
        let isHere = focus.isFirstResponder && window?.isKeyWindow == true
        guard isHere != focus.isHere else { return }
        focus.isHere = isHere
        terminal.report(focus: isHere)
        keepCursorLit()
        focus.blinking?.cancel()
        if isHere {
            // A terminal shown in two places has the size of the one in use.
            fitSoon()
            focus.blinking = Task { [weak self] in
                while let rest = self?.timeToBlink, (try? await Task.sleep(for: .seconds(rest))) != nil { self?.updateSoon() }
            }
        }
        updateSoon()
    }

    private var timeToBlink: Double { blink.rest(at: now) }

    /// While somebody types.
    func keepCursorLit() { blink.start = now }

    func keepCursorLitWhileItMoves() {
        guard screen.cursorPlace != focus.cursorPlace else { return }
        focus.cursorPlace = screen.cursorPlace
        keepCursorLit()
    }
}

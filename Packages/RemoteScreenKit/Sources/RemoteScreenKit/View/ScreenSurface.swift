import AppKit

/// Shows the picture of a machine, and hears the keyboard and the pointer for it.
final class ScreenSurface: NSView {
    var screen: RemoteScreen {
        didSet {
            guard screen !== oldValue else { return }
            oldValue.hands?.letGo()
            oldValue.look(false, from: ObjectIdentifier(self))
            tellIfSeen()
            needsDisplay = true
        }
    }
    private let picture = CALayer()
    /// What the pointer of this Mac looks like over the picture.
    private var pointer: (fit: Fit, shape: PointerShape?, cursor: NSCursor)?
    private var windowWatch: [any NSObjectProtocol] = []

    init(_ screen: RemoteScreen) {
        self.screen = screen
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        picture.isOpaque = true
        picture.contentsGravity = .resize
        // Nothing slides or fades between two pictures.
        picture.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(picture)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
        setAccessibilityRole(.image)
        setAccessibilityLabel("Écran de la machine")
        setAccessibilityElement(true)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("never in a nib") }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    var fit: Fit? {
        screen.size.flatMap { Fit(picture: $0, in: bounds.size, pixelsPerPoint: window?.backingScaleFactor ?? 2) }
    }

    /// The graphics card does the drawing: a new picture is only another one to look at. AppKit calls again when what is read here changes.
    override func updateLayer() {
        let fit = fit
        picture.frame = fit?.frame ?? .zero
        picture.contents = fit == nil ? nil : screen.picture?.surface
        picture.magnificationFilter = fit?.isWhole == true ? .nearest : .linear
        // Far smaller than it is, a line of the picture could fall between two of the display.
        picture.minificationFilter = (fit?.scale ?? 1) < 0.5 ? .trilinear : .linear
        if screen.hands?.wantsMoves != true { keepPointer(false) }
        showPointer(fit)
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        needsDisplay = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    /// In a window it takes the keyboard, unless something else has it.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowWatch.forEach(NotificationCenter.default.removeObserver)
        windowWatch = []
        tellIfSeen()
        guard let window else { return letGo() }
        watch(NSWindow.didResignKeyNotification) { $0.letGo() }
        watch(NSWindow.didChangeOcclusionStateNotification) { $0.tellIfSeen() }
        if window.firstResponder == nil || window.firstResponder === window { window.makeFirstResponder(self) }
    }

    private func watch(_ news: Notification.Name, _ act: @escaping @MainActor (ScreenSurface) -> Void) {
        windowWatch.append(NotificationCenter.default.addObserver(forName: news, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { act(self) } }
        })
    }

    override func viewDidHide() {
        super.viewDidHide()
        tellIfSeen()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        tellIfSeen()
    }

    /// A window behind others, in the Dock or on another desktop shows nothing. One that is on no display is drawn into a picture.
    private func tellIfSeen() {
        let isSeen = window.map { $0.occlusionState.contains(.visible) || $0.isVisible && $0.screen == nil } ?? false
        screen.look(isSeen && !isHiddenOrHasHiddenAncestor, from: ObjectIdentifier(self))
    }

    override var acceptsFirstResponder: Bool { true }

    override func resignFirstResponder() -> Bool {
        letGo()
        return super.resignFirstResponder()
    }

    func letGo() {
        keepPointer(false)
        screen.hands?.letGo()
    }

    private func showPointer(_ fit: Fit?) {
        guard fit != pointer?.fit || screen.pointer != pointer?.shape else { return }
        pointer = fit.map { ($0, screen.pointer, screen.pointer.map($0.cursor) ?? .dot) }
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        if let pointer { addCursorRect(pointer.fit.frame, cursor: pointer.cursor) }
    }
}

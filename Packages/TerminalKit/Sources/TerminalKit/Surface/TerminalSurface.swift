import AppKit

/// Draws a terminal, and takes the keyboard and the mouse for it. Each of its files is about one thing it does.
final class TerminalSurface: NSView {
    /// What the app chooses.
    struct Outfit: Equatable {
        var colors: Colors
        var fontSize: CGFloat
        var margin: CGFloat
    }

    let terminal: Terminal
    let scroller = TerminalScroller()
    private(set) var outfit: Outfit
    private(set) var typeface: Typeface

    /// What is on the display, and what is about to be.
    var shown: Picture?
    var updating = Updating()
    /// Waits for the window to rest before the machine hears of its size.
    var fitting: Task<Void, Never>?
    var isFitted = false

    var focus = Focus()
    var blink = Blink()
    /// What an input method is still putting together.
    var composition = Composition() { didSet { updateSoon() } }

    var drag: MouseDrag?
    var wheel = Wheel()
    var tracking: NSTrackingArea?

    /// The text as VoiceOver reads it. Made when it is asked for, and kept until something changes.
    private var reading: (revision: Int, text: ReadableText)?
    var told = (revision: 0, time: 0.0)

    init(_ terminal: Terminal, _ outfit: Outfit) {
        (self.terminal, self.outfit) = (terminal, outfit)
        typeface = Typeface(size: outfit.fontSize, scale: NSScreen.main?.backingScaleFactor ?? 2)
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layerContentsPlacement = .topLeft
        clipsToBounds = true
        focusRingType = .none
        scroller.onScroll = { [weak self] in self?.hasScrolled() }
        addSubview(scroller)
        terminal.use(outfit.colors)
        watch()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("only made in code") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    var screen: Screen { terminal.screen }
    var metrics: CellMetrics { typeface.metrics }
    var now: Double { ProcessInfo.processInfo.systemUptime }

    var readable: ReadableText {
        if let reading, reading.revision == terminal.revision { return reading.text }
        let text = ReadableText(screen)
        reading = (terminal.revision, text)
        return text
    }

    func wear(_ outfit: Outfit) {
        guard outfit != self.outfit else { return }
        self.outfit = outfit
        terminal.use(outfit.colors)
        renewTypeface()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        guard let window, window.backingScaleFactor != 1 / metrics.pixel else { return }
        renewTypeface()
    }

    private func renewTypeface() {
        typeface = Typeface(size: outfit.fontSize, scale: window?.backingScaleFactor ?? 1 / metrics.pixel)
        shown = nil
        update()
        fitSoon()
    }
}

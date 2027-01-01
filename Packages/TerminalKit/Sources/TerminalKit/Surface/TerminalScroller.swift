import AppKit

/// The scroll bar of a terminal, the one of the system: it shows while it is of use, and can be pulled.
///
/// It lies over the text and holds none of it. The surface below draws the lines it is scrolled to.
final class TerminalScroller: NSScrollView {
    /// As long as the text, so that the bar tells the truth.
    private final class Paper: NSView {
        override var isFlipped: Bool { true }
    }

    var onScroll: () -> Void = {}
    private let paper = Paper()

    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        automaticallyAdjustsContentInsets = false
        horizontalScrollElasticity = .none
        documentView = paper
        contentView.drawsBackground = false
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(hasScrolled), name: NSView.boundsDidChangeNotification, object: contentView)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("only made in code") }

    /// Over the text, whatever the Mac prefers: a bar with a place of its own would take columns from the machine at the first line that scrolls away.
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }

    /// Only the bar can be pressed.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) as? NSScroller }
    override func accessibilityChildren() -> [Any]? { nil }

    /// How much text is above what is seen.
    var offset: CGFloat { contentView.bounds.minY }
    var lastOffset: CGFloat { max(paper.frame.height - contentView.bounds.height, 0) }
    var isAtEnd: Bool { offset >= lastOffset - 1 }

    func setLength(_ length: CGFloat) {
        let size = NSSize(width: contentView.bounds.width, height: length)
        if paper.frame.size != size { paper.setFrameSize(size) }
    }

    func scroll(to offset: CGFloat) {
        let offset = min(max(offset, 0), lastOffset)
        guard offset != self.offset else { return }
        contentView.scroll(to: NSPoint(x: 0, y: offset))
        reflectScrolledClipView(contentView)
    }

    @objc private func hasScrolled() { onScroll() }
}

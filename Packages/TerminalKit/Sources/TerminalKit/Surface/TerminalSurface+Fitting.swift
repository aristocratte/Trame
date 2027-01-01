import AppKit

/// Its size, and that of the grid.
extension TerminalSurface {
    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        if scroller.frame != bounds { scroller.frame = bounds }
        shown = nil
        update()
        fitSoon()
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        fit()
    }

    /// Ten times a second at most while a window is pulled: each time, the machine has everything to draw again.
    func fitSoon() {
        guard fitting == nil else { return }
        let wait = isFitted ? 0.1 : 0
        fitting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            self?.fit()
        }
    }

    private func fit() {
        fitting?.cancel()
        fitting = nil
        guard let grid = metrics.grid(in: bounds.size, margin: outfit.margin) else { return }
        isFitted = true
        terminal.fit(grid)
    }
}

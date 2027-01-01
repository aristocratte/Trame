import AppKit
import SwiftUI

/// Tells whether what is typed goes to the view it lies behind.
///
/// `FocusState` does not always know: the view of a screen takes the keyboard by itself, before SwiftUI has seen it.
struct KeyboardWatch: NSViewRepresentable {
    @Binding var hasKeyboard: Bool

    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) { view.tell = { if hasKeyboard != $0 { hasKeyboard = $0 } } }

    final class Watcher: NSView {
        var tell: ((Bool) -> Void)?
        private var watch: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watch = window?.observe(\.firstResponder, options: .initial) { [weak self] _, _ in
                Task { @MainActor in self?.lookSoon() }
            }
        }

        /// The one in front takes its new size a little before or after this one.
        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            lookSoon()
        }

        /// Never in the middle of an update of the views.
        private func lookSoon() { Task { look() } }

        /// The one that has the keyboard and lies within these bounds is the one in front. Everything else in the window is outside of them, or larger.
        private func look() {
            guard let window, let view = window.firstResponder as? NSView, view.window === window else { return tell?(false) ?? () }
            let (mine, its) = (convert(bounds, to: nil), view.convert(view.bounds, to: nil))
            tell?(!its.isEmpty && mine.insetBy(dx: -1, dy: -1).contains(its))
        }
    }
}

import AppKit
import SwiftUI

/// Gives the keyboard back to whoever had it before a passing view took it.
struct FocusReturn: NSViewRepresentable {
    func makeNSView(context: Context) -> Keeper { Keeper() }
    func updateNSView(_ view: Keeper, context: Context) {}
    static func dismantleNSView(_ view: Keeper, coordinator: ()) { view.giveBack() }

    final class Keeper: NSView {
        private weak var place: NSWindow?
        private weak var owner: NSResponder?
        private var selection: NSRange?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, place == nil else { return }
            place = window
            // Every field of a window types in the same editor: what counts is whom it works for.
            if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor {
                owner = editor.delegate as? NSView
                selection = editor.selectedRange()
            } else {
                owner = window.firstResponder
            }
        }

        func giveBack() {
            let (window, owner, selection) = (place, owner, selection)
            // Once the passing view has let go of it.
            Task { @MainActor in
                // It may have left with its page in the meantime.
                guard let window, let owner, owner === window || (owner as? NSView)?.window === window, window.makeFirstResponder(owner) else { return }
                if let selection { (window.firstResponder as? NSTextView)?.setSelectedRange(selection) }
            }
        }
    }
}

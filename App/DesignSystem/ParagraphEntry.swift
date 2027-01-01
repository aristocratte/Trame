import AppKit
import SwiftUI

/// A field for several lines, where Return starts a new one: notes, variables.
struct ParagraphEntry: View {
    let title: String
    @Binding var text: String
    var prompt = ""
    /// As tall as its text, between these.
    var lines = 2...8
    /// Ready to go on at the end of the text as soon as it shows.
    var opensFocused = false

    @State private var isFocused = false

    var body: some View {
        // The same text, unseen, gives the height.
        Text(text.isEmpty || text.hasSuffix("\n") ? text + " " : text)
            .lineLimit(lines)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .hidden()
            .overlay { ParagraphEditor(title: title, text: $text, isFocused: $isFocused, opensFocused: opensFocused) }
            .restingPrompt(prompt, isShown: text.isEmpty, at: .topLeading)
            .font(.text)
            .lineSpacing(ParagraphEditor.lineSpacing)
            .padding(10)
            .modifier(EntrySurface(isFocused: isFocused, isRefused: false))
    }
}

/// The text view of the Mac itself. A `TextField` selects everything on Return, and the next letter erases the text; a `TextEditor` whose caret is placed cannot undo.
private struct ParagraphEditor: NSViewRepresentable {
    let title: String
    @Binding var text: String
    @Binding var isFocused: Bool
    let opensFocused: Bool

    @Environment(\.isEnabled) private var isEnabled

    static let lineSpacing = 3.0

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let editor = Editor(frame: .zero)
        editor.delegate = context.coordinator
        context.coordinator.editor = editor
        editor.focusChanged = { [coordinator = context.coordinator] in coordinator.parent.isFocused = $0 }
        editor.isRichText = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.insertionPointColor = NSColor(Theme.accent)
        editor.selectedTextAttributes = [.backgroundColor: NSColor(Theme.accent.mix(with: Theme.control, by: 0.55))]
        editor.setAccessibilityLabel(title)

        let style = NSMutableParagraphStyle()
        style.lineSpacing = Self.lineSpacing
        editor.defaultParagraphStyle = style
        editor.typingAttributes = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(Theme.ink), .paragraphStyle: style]

        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.widthTracksTextView = true
        editor.isVerticallyResizable = true
        editor.autoresizingMask = .width
        write(text, in: editor)

        let scroll = NSScrollView()
        scroll.documentView = editor
        scroll.drawsBackground = false
        scroll.verticalScrollElasticity = .none
        if opensFocused {
            // It has no window yet.
            Task { @MainActor in
                editor.window?.makeFirstResponder(editor)
                editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
            }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? Editor else { return }
        editor.isEditable = isEnabled
        // Changed from elsewhere: what was typed before can no longer be undone.
        if editor.string != text {
            write(text, in: editor)
            editor.undoManager?.removeAllActions(withTarget: editor.textStorage as Any)
        }
    }

    private func write(_ text: String, in editor: NSTextView) {
        editor.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: editor.typingAttributes))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ParagraphEditor
        weak var editor: NSTextView?

        init(_ parent: ParagraphEditor) {
            self.parent = parent
            super.init()
            // Undoing changes the text without a word to its delegate.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(undid), name: name, object: nil)
            }
        }

        func textDidChange(_ notification: Notification) { take() }

        @objc private func undid(_ notification: Notification) {
            if let editor, notification.object as? UndoManager === editor.undoManager { take() }
        }

        private func take() {
            if let editor, parent.text != editor.string { parent.text = editor.string }
        }

        /// Tab goes to the next field, as in the rest of a form.
        func textView(_ editor: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertTab(_:)): editor.window?.selectNextKeyView(nil)
            case #selector(NSResponder.insertBacktab(_:)): editor.window?.selectPreviousKeyView(nil)
            // Otherwise Escape would offer to complete the word, instead of closing the sheet.
            case #selector(NSResponder.cancelOperation(_:)): editor.nextResponder?.cancelOperation(nil)
            default: return false
            }
            return true
        }
    }

    private final class Editor: NSTextView {
        var focusChanged: ((Bool) -> Void)?

        override func becomeFirstResponder() -> Bool {
            let isTaken = super.becomeFirstResponder()
            if isTaken { tell(true) }
            return isTaken
        }

        override func resignFirstResponder() -> Bool {
            let isLeft = super.resignFirstResponder()
            if isLeft { tell(false) }
            return isLeft
        }

        /// Not while a view is being drawn.
        private func tell(_ isFocused: Bool) {
            Task { @MainActor in focusChanged?(isFocused) }
        }
    }
}

import AppKit
import SwiftUI

/// A field that is the question itself: a symbol, room to type, and what goes with it at the other end.
struct WideEntry<Accessory: View>: View {
    let title: String
    let symbol: String
    @Binding var text: String
    var prompt = ""
    var isSecret = false
    /// Turns the ring red: this is the one that was refused.
    var isRefused = false
    @ViewBuilder let accessory: Accessory
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isFocused ? Theme.ink : Theme.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Group {
                if isSecret { SecureField(title, text: $text, prompt: Text(verbatim: "")) } else { TextField(title, text: $text, prompt: Text(verbatim: "")) }
            }
            .textFieldStyle(.plain)
            .foregroundStyle(Theme.ink)
            .focused($isFocused)
            .restingPrompt(prompt, isShown: text.isEmpty)
            .accessibilityLabel(title)
            accessory
        }
        .font(.system(size: 14))
        .monospacedDigit()
        .padding(.horizontal, 12)
        .frame(height: 40)
        .modifier(EntrySurface(isFocused: isFocused, isRefused: isRefused))
        .onTapGesture { isFocused = true }
        .background { if isSecret, isFocused { SecretTint() } }
    }
}

/// A secure field keeps the colours of the system for its caret and its selection, whatever the tint around it.
private struct SecretTint: NSViewRepresentable {
    /// What the tint makes of a selection in the other fields.
    private static let selection = Color(light: 0xF4CBB7, dark: 0x875E4C)

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        // Once the field has its editor, which is not yet the case.
        DispatchQueue.main.async {
            guard let editor = view.window?.firstResponder as? NSTextView else { return }
            editor.insertionPointColor = NSColor(Theme.accent)
            editor.selectedTextAttributes[.backgroundColor] = NSColor(Self.selection)
        }
    }
}

extension WideEntry where Accessory == EmptyView {
    init(title: String, symbol: String, text: Binding<String>, prompt: String = "", isSecret: Bool = false, isRefused: Bool = false) {
        self.init(title: title, symbol: symbol, text: text, prompt: prompt, isSecret: isSecret, isRefused: isRefused) { EmptyView() }
    }
}

import SwiftUI

/// A field to type in. Hollow words say what goes there when it is empty.
struct TextEntry: View {
    let title: String
    @Binding var text: String
    var prompt = ""
    var isSecret = false
    /// Turns the ring red: what is typed cannot be sent.
    var isRefused = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecret {
                SecureField(title, text: $text, prompt: .prompt(prompt, isFocused: isFocused))
            } else {
                TextField(title, text: $text, prompt: .prompt(prompt, isFocused: isFocused))
            }
        }
        .textFieldStyle(.plain)
        .foregroundStyle(Theme.ink)
        .focused($isFocused)
        .restingPrompt(prompt, isShown: text.isEmpty && !isFocused)
        .font(.text)
        .monospacedDigit()
        .padding(.horizontal, 10)
        .frame(height: 30)
        .modifier(EntrySurface(isFocused: isFocused, isRefused: isRefused))
        .onTapGesture { isFocused = true }
        .accessibilityLabel(title)
    }
}

extension Text {
    fileprivate static func prompt(_ words: String, isFocused: Bool) -> Text {
        Text(verbatim: isFocused ? words : "").foregroundStyle(Theme.secondary)
    }
}

extension View {
    /// The words of an empty field. The system draws them nearly as bright as a value until the field is clicked, as if it were filled.
    func restingPrompt(_ words: String, isShown: Bool, at place: Alignment = .leading) -> some View {
        overlay(alignment: place) {
            if isShown {
                Text(verbatim: words)
                    .foregroundStyle(Theme.secondary)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Whether a field holds something that cannot be sent. The sheet around it then keeps its button off.
struct RefusedEntry: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() || value }
}

/// The ground of a field, and the ring around it.
struct EntrySurface: ViewModifier {
    let isFocused: Bool
    let isRefused: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .tint(Theme.accent)
            .background(isFocused || isHovered ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control)
                    .strokeBorder(isRefused ? Theme.danger : Theme.accent, lineWidth: 1.5)
                    .opacity(isRefused || isFocused ? 1 : 0)
            }
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .animation(Motion.hover, value: isFocused)
            .animation(Motion.hover, value: isHovered)
            .preference(key: RefusedEntry.self, value: isRefused)
    }
}

/// One of a list too long to show. A value nobody foresaw is shown as it is rather than hidden.
struct PickerField<Value: Hashable & Sendable>: View {
    let title: String
    @Binding var selection: Value
    let choices: [Choice<Value>]
    @State private var isHovered = false

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(choices) { Text($0.title).tag($0.value) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 8) {
                Text(choices.first { $0.value == selection }?.title ?? String(describing: selection))
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isHovered ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityLabel(title)
    }
}

/// Less and more, one step at a time.
struct StepButtons: View {
    let title: String
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>

    var body: some View {
        HStack(spacing: 2) {
            StepButton(symbol: "minus", title: "Moins de \(title.lowercased())") { value = max(range.lowerBound, value - step) }
                .disabled(value <= range.lowerBound)
            StepButton(symbol: "plus", title: "Plus de \(title.lowercased())") { value = min(range.upperBound, value + step) }
                .disabled(value >= range.upperBound)
        }
        .padding(2)
        .background(Theme.control, in: .rect(cornerRadius: Radius.control))
    }
}

private struct StepButton: View {
    let symbol: String
    let title: String
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.muted)
                .frame(width: 28, height: 26)
                .background(isHovered && isEnabled ? Theme.thumb : .clear, in: .rect(cornerRadius: Radius.control - 2))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
    }
}

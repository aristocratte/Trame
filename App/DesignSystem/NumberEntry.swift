import SwiftUI

/// What a text makes as a number.
nonisolated struct NumberRule: Hashable, Sendable {
    let range: ClosedRange<Double>
    var isWhole = false
    /// An empty field is a number that is not set. Otherwise it only means that nothing has been typed yet.
    var canBeEmpty = true

    /// `nil` when it makes no number, or one that is not allowed.
    func read(_ text: String) -> Double?? {
        let typed = text.filter { !$0.isWhitespace }.replacing(",", with: ".")
        if typed.isEmpty { return canBeEmpty ? .some(nil) : nil }
        // `Double` alone would take `1e3`, `nan` and a sign.
        guard typed.allSatisfy({ $0.isASCIIDigit || $0 == "." }), !isWhole || !typed.contains("."), let number = Double(typed), range.contains(number) else { return nil }
        return number
    }

    func write(_ number: Double?) -> String {
        number?.formatted(.number.grouping(.never).precision(.fractionLength(0...6)).locale(.french)) ?? ""
    }
}

/// A number and its unit. Every digit counts at once. One that is not allowed turns the ring red and changes nothing.
struct NumberEntry: View {
    let title: String
    @Binding var value: Double?
    let unit: String?
    /// What happens when it is empty.
    let prompt: String
    let rule: NumberRule

    @State private var typing: Typing<Double?>?
    @FocusState private var isFocused: Bool

    private init(title: String, value: Binding<Double?>, unit: String?, prompt: String, rule: NumberRule) {
        _value = value
        (self.title, self.unit, self.prompt, self.rule) = (title, unit, prompt, rule)
    }

    init(title: String, value: Binding<Double?>, unit: String? = nil, range: ClosedRange<Double> = 0...1e9, prompt: String = "") {
        self.init(title: title, value: value, unit: unit, prompt: prompt, rule: NumberRule(range: range))
    }

    init(title: String, value: Binding<Int?>, unit: String? = nil, range: ClosedRange<Int> = 0...1_000_000_000, prompt: String = "") {
        self.init(
            title: title, value: Binding { value.wrappedValue.map(Double.init) } set: { value.wrappedValue = $0.map { Int($0) } }, unit: unit, prompt: prompt,
            rule: NumberRule(range: Double(range.lowerBound)...Double(range.upperBound), isWhole: true)
        )
    }

    /// For a number there always is.
    init(title: String, value: Binding<Int>, unit: String? = nil, range: ClosedRange<Int>) {
        self.init(
            title: title, value: Binding { Double(value.wrappedValue) } set: { if let number = $0 { value.wrappedValue = Int(number) } }, unit: unit, prompt: "",
            rule: NumberRule(range: Double(range.lowerBound)...Double(range.upperBound), isWhole: true, canBeEmpty: false)
        )
    }

    var body: some View {
        let typing = typing.still(value)
        let text = typing?.text ?? rule.write(value)
        HStack(spacing: 6) {
            // A prompt of its own would come with the focus, and push what is typed out of the box: this field starts on its right.
            TextField(title, text: Binding(get: { text }, set: type), prompt: Text(verbatim: ""))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Theme.ink)
                .focused($isFocused)
                .onSubmit { if typing?.isRefused != true { self.typing = nil } }
                .restingPrompt(prompt, isShown: text.isEmpty && !isFocused, at: .trailing)
            if let unit, !text.isEmpty || isFocused {
                Text(unit).foregroundStyle(Theme.secondary)
            }
        }
        .font(.text)
        .monospacedDigit()
        .padding(.horizontal, 10)
        .frame(height: 30)
        .modifier(EntrySurface(isFocused: isFocused, isRefused: typing?.isRefused == true))
        .onTapGesture { isFocused = true }
        .onChange(of: isFocused) { if !isFocused { self.typing = nil } }
        .accessibilityLabel(title)
    }

    private func type(_ text: String) {
        var typing = typing.still(value) ?? Typing(rule.write(value), over: value)
        typing.type(text) { text, _ in rule.read(text) }
        // Together: one after the other, they would disagree for a moment, and the field would take the old number back.
        (self.typing, value) = (typing, typing.given)
    }
}

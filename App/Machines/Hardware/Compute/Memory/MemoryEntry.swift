import SwiftUI

/// An amount of memory to type: `4 Go`, `512 Mo`.
struct MemoryEntry: View {
    let title: String
    @Binding var amount: Int64
    let range: ClosedRange<Int64>
    /// What the host has: helps to guess what a number alone means.
    let host: Int64?

    @State private var typing: Typing<Int64>?
    @FocusState private var isFocused: Bool

    var body: some View {
        let typing = typing.still(amount)
        TextEntry(title: title, text: Binding(get: { typing?.text ?? written }, set: type), isRefused: typing?.isRefused == true)
            .multilineTextAlignment(.trailing)
            .focused($isFocused)
            .onSubmit { if typing?.isRefused != true { self.typing = nil } }
            .onChange(of: isFocused) { if !isFocused { self.typing = nil } }
    }

    private var written: String {
        let (number, unit) = MemoryText.exact(amount)
        return "\(number)\u{00A0}\(unit)"
    }

    private func type(_ text: String) {
        var typing = typing.still(amount) ?? Typing(written, over: amount)
        typing.type(text) { text, origin in
            MemoryText.read(text, insteadOf: origin, on: host).map { min(range.upperBound, max(range.lowerBound, $0)) }
        }
        // Together: drawn one after the other, they would not agree for a moment, and the field would take the old value back.
        withAnimation(Motion.state) { (self.typing, amount) = (typing, typing.given) }
    }
}

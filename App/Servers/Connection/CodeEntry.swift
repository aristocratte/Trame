import SwiftUI

/// Six digits, each in its place. One field holds them all, so that a code can be pasted whole.
struct CodeEntry: View {
    @Binding var code: String
    var isRefused = false
    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled

    private static let length = ConnectionFlow.codeLength

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<Self.length, id: \.self) { index in
                // Cut in two, the way authenticator apps show them.
                if index == Self.length / 2 { Color.clear.frame(width: 8, height: 1) }
                cell(index)
            }
        }
        .accessibilityHidden(true)
        .overlay {
            TextField("Code à six chiffres", text: Binding { code } set: { code = String($0.filter(\.isASCIIDigit).prefix(Self.length)) }, prompt: Text(verbatim: ""))
                .textFieldStyle(.plain)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                // There to be typed in: the digits show in their places.
                .foregroundStyle(.clear)
                .tint(.clear)
                .opacity(0.02)
        }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        // Off while a code is on its way, it loses the focus: the next one can be typed at once.
        .task(id: isEnabled) {
            guard isEnabled else { return }
            // The sheet has to make room for it first.
            try? await Task.sleep(for: .milliseconds(100))
            isFocused = true
        }
    }

    private func cell(_ index: Int) -> some View {
        let digit = index < code.count ? String(code[code.index(code.startIndex, offsetBy: index)]) : ""
        let isNext = isFocused && index == min(code.count, Self.length - 1)
        return Text(digit)
            .font(.system(size: 22, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .contentTransition(.opacity)
            .frame(width: 48, height: 56)
            .background(isNext ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control + 2))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control + 2)
                    .strokeBorder(isRefused ? Theme.danger : Theme.accent, lineWidth: 1.5)
                    .opacity(isRefused || isNext ? 1 : 0)
            }
            .animation(Motion.hover, value: isNext)
            .animation(Motion.hover, value: digit)
    }
}

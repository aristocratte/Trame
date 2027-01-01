import SwiftUI

/// A large figure that can be typed over.
struct FigureEntry: View {
    let title: String
    let number: String
    let unit: String
    /// `nil` until it is pressed, and again when the typing is over.
    @Binding var text: String?
    /// What is typed makes no sense: Return does not close the field.
    let isRefused: Bool
    /// Leaves everything as it was.
    let cancel: () -> Void

    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private static let font = Font.system(size: 28, weight: .semibold)
    private static let height = 42.0

    var body: some View {
        Group {
            if let text { field(text) } else { figure }
        }
        .font(Self.font)
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .padding(.leading, -10)
        .accessibilityLabel(title)
        .accessibilityValue("\(number) \(unit)")
    }

    private var figure: some View {
        Button {
            text = "\(number) \(unit)"
            isFocused = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(number)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: Self.height)
            .background(isHovered ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointerStyle(.horizontalText)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
    }

    private func field(_ typed: String) -> some View {
        TextField(title, text: Binding { typed } set: { if text != nil { text = $0 } })
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onSubmit { if !isRefused { text = nil } }
            .onExitCommand(perform: cancel)
            .onChange(of: isFocused) { if !isFocused { text = nil } }
            .padding(.horizontal, 10)
            .frame(width: 170, height: Self.height)
            .modifier(EntrySurface(isFocused: true, isRefused: isRefused))
            .onDisappear { isHovered = false }
    }
}

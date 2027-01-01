import SwiftUI

/// One of a list where each deserves a line: an image, a machine, a device of the server.
struct ChoiceLine: View {
    let title: String
    var detail: String?
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isSelected ? Theme.onAccent : Theme.muted, Theme.accent)
                Text(title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                    .truncationMode(.middle)
                Spacer(minLength: 12)
                if let detail {
                    Text(detail)
                        .font(.small)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                        .layoutPriority(1)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control + 2))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control + 2)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Questions two by two.
struct FieldGrid<Fields: View>: View {
    @ViewBuilder let fields: Fields

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: 2), alignment: .leading, spacing: 16) { fields }
    }
}

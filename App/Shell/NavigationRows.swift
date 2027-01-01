import SwiftUI

/// Rows under a title that folds them.
struct NavigationGroup<Rows: View, Accessory: View>: View {
    let title: String
    @Binding var isOpen: Bool
    @ViewBuilder let rows: Rows
    /// At the end of the title: `GroupAddButton`.
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(Motion.layout) { isOpen.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(title).font(.system(size: 12, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                        Spacer()
                    }
                    .foregroundStyle(Theme.secondary)
                    .padding(.leading, 9)
                    .frame(height: 26)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? "Ouvert" : "Fermé")
                accessory
            }
            if isOpen { rows.transition(.opacity) }
        }
    }
}

extension NavigationGroup where Accessory == EmptyView {
    init(title: String, isOpen: Binding<Bool>, @ViewBuilder rows: () -> Rows) {
        self.init(title: title, isOpen: isOpen, rows: rows) { EmptyView() }
    }
}

/// Puts one more thing in a group.
struct GroupAddButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isHovered ? Theme.ink : Theme.secondary)
                .frame(width: 26, height: 26)
                .background(isHovered ? Theme.sidebarRowHover : .clear, in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        // Its sign stands under the figures of the rows.
        .padding(.trailing, 2)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Something to go to.
struct NavigationRow: View {
    let title: String
    let symbol: String
    var tint: Color?
    var detail: String?
    /// Something in there has been changed and not applied.
    var isMarked = false
    /// The head of what shows under it.
    var isOpen = false
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(tint ?? (isSelected ? Theme.ink : Theme.muted))
                    .frame(width: 18)
                Text(title)
                    .font(isOpen ? .label.weight(.semibold) : .label)
                    .foregroundStyle(isSelected || isHovered || isOpen ? Theme.ink : Theme.secondary)
                if isMarked {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 6, height: 6)
                        .accessibilityLabel("Modifications à appliquer")
                }
                Spacer(minLength: 4)
                if let detail {
                    Text(detail)
                        .font(.small)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(isSelected ? Theme.sidebarRow : isHovered ? Theme.sidebarRowHover : .clear, in: .rect(cornerRadius: Radius.control + 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

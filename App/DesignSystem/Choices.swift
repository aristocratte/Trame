import SwiftUI

/// One of several values, as people call it.
nonisolated struct Choice<Value: Hashable & Sendable>: Identifiable, Sendable {
    let value: Value
    let title: String

    init(_ value: Value, _ title: String) {
        self.value = value
        self.title = title
    }

    var id: Value { value }
}

/// A short choice, all of it visible. A thumb slides to the current value.
struct Segments<Value: Hashable & Sendable>: View {
    let choices: [Choice<Value>]
    @Binding var selection: Value
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices) { choice in
                let isSelected = choice.value == selection
                Button {
                    withAnimation(Motion.state) { selection = choice.value }
                } label: {
                    Text(choice.title)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Theme.ink : Theme.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Radius.control - 2)
                                    .fill(Theme.thumb)
                                    .matchedGeometryEffect(id: "current", in: namespace)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Theme.control, in: .rect(cornerRadius: Radius.control))
    }
}

/// On or off.
struct Switch: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { isOn.toggle() } label: {
            Capsule()
                .fill(isOn ? Theme.accent : Theme.track)
                .frame(width: 36, height: 21)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .padding(2.5)
                }
                .opacity(isEnabled ? 1 : 0.6)
                .animation(Motion.state, value: isOn)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "Activé" : "Désactivé")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Any number of short values, each on or off.
struct ToggleSet: View {
    let choices: [Choice<String>]
    @Binding var selection: [String]

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(choices) { choice in
                let isOn = selection.contains(choice.value)
                Button {
                    withAnimation(Motion.state) {
                        if isOn { selection.removeAll { $0 == choice.value } } else { selection.append(choice.value) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isOn ? "checkmark" : "plus")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(isOn ? Theme.accent : Theme.muted)
                            .contentTransition(.symbolEffect(.replace))
                        Text(choice.title)
                            .font(.label)
                            .foregroundStyle(isOn ? Theme.ink : Theme.secondary)
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(isOn ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
            }
        }
    }
}

/// A choice worth a picture: what it looks like above, its name below, a ring when it is the one.
struct ChoiceCard<Picture: View>: View {
    let title: String
    var detail: String?
    let isSelected: Bool
    let select: () -> Void
    /// Drawn on the block surface, 84 points high.
    @ViewBuilder let picture: Picture

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 0) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: 84)
                    .background(Theme.page, in: .rect(cornerRadius: Radius.tile - 2))
                    .clipShape(.rect(cornerRadius: Radius.tile - 2))
                    .accessibilityHidden(true)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.label)
                            .foregroundStyle(Theme.ink)
                        if let detail {
                            Text(detail)
                                .font(.small)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Theme.onAccent, Theme.accent)
                        .opacity(isSelected ? 1 : 0)
                }
                .padding(.horizontal, 9)
                .frame(height: detail == nil ? 34 : 46)
            }
            .padding(4)
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.tile + 2))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile + 2)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Cards of one width, as many on a line as there is room for.
struct ChoiceGrid<Cards: View>: View {
    var minimum = 136.0
    @ViewBuilder let cards: Cards

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum, maximum: minimum * 1.45), spacing: 10)], alignment: .leading, spacing: 10) {
            cards
        }
    }
}

/// One after the other, on as many lines as it takes.
struct FlowRow: Layout {
    var spacing = 8.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(of: subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: lines.map(\.width).max() ?? 0,
            height: lines.map(\.height).reduce(0, +) + spacing * Double(max(0, lines.count - 1))
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(of: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in line.range {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += line.height + spacing
        }
    }

    private struct Line {
        var range: Range<Int>
        var width: Double
        var height: Double
    }

    private func lines(of subviews: Subviews, width: Double) -> [Line] {
        var lines: [Line] = []
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if let last = lines.last, last.width + spacing + size.width <= width {
                lines[lines.count - 1] = Line(range: last.range.lowerBound..<index + 1, width: last.width + spacing + size.width, height: max(last.height, size.height))
            } else {
                lines.append(Line(range: index..<index + 1, width: size.width, height: size.height))
            }
        }
        return lines
    }
}

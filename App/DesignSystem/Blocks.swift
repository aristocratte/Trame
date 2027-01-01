import SwiftUI

/// A named part of a page, on its own surface.
struct Block<Content: View, Actions: View>: View {
    let title: String
    /// A count or an amount worth reading next to the title.
    var detail: String?
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.blockTitle)
                    .foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail)
                        .font(.text)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 12)
                actions
            }
            .lineLimit(1)
            .frame(minHeight: 30)
            content
        }
        .padding(.horizontal, Spacing.inset)
        .padding(.top, 12)
        .padding(.bottom, Spacing.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
    }
}

extension Block where Actions == EmptyView {
    init(title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, content: content) { EmptyView() }
    }
}

/// What something is, in a symbol on a small square. Its colour says how it goes, grey when there is nothing to say.
struct IconTile: View {
    let symbol: String
    var tint: Color?
    var side = 32.0

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.44, weight: .medium))
            .foregroundStyle(tint ?? Theme.secondary)
            .frame(width: side, height: side)
            .background(tint.map { Theme.block.mix(with: $0, by: 0.17) } ?? Theme.control, in: .rect(cornerRadius: side * 0.27))
            .accessibilityHidden(true)
    }
}

/// The app itself, beside what it talks to.
struct AppTile: View {
    var side = 32.0

    var body: some View {
        Image("Mark")
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.63)
            .foregroundStyle(Theme.onAccent)
            .frame(width: side, height: side)
            .background(Theme.accent, in: .rect(cornerRadius: side * 0.27))
            .accessibilityHidden(true)
    }
}

/// A share of a whole as a row of thin strokes.
struct Ticks: View {
    /// 0 to 1.
    let share: Double
    let color: Color
    var height = 10.0

    var body: some View {
        StrokeStrip { index, count in
            // Something is always more than nothing.
            let lit = share > 0 ? max(1, Int((share * Double(count)).rounded())) : 0
            return index < lit ? color : Theme.track
        }
        .frame(height: height)
        .animation(Motion.state, value: share)
    }
}

/// A figure that matters: its name on the frame, the value and its share inside. Pressing it can change what is shown below.
struct KeyFigure: View {
    let title: String
    let symbol: String
    let value: String
    let note: String
    /// 0 to 1. `nil` when the figure is not a share of anything.
    let share: Double?
    let color: Color
    var isSelected = false
    let select: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isSelected ? color : Theme.secondary)
                    Text(title)
                        .font(.label)
                        .foregroundStyle(isSelected || isHovered ? Theme.ink : Theme.secondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                VStack(alignment: .leading, spacing: 10) {
                    Text(value)
                        .font(.figure)
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                        .animation(Motion.state, value: value)
                    Ticks(share: share ?? 0, color: color)
                        .opacity(share == nil ? 0 : 1)
                    Text(note)
                        .font(.small)
                        .foregroundStyle(Theme.secondary)
                }
                .monospacedDigit()
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(Theme.block, in: .rect(cornerRadius: Radius.tile))
            }
            .padding(4)
            .background(isHovered ? Theme.control : Theme.well, in: .rect(cornerRadius: Radius.block))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.block)
                    .strokeBorder(color, lineWidth: 1.5)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A name and its value, in a list of facts.
struct FactRow<Value: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let value: Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 16)
            Text(title)
                .foregroundStyle(Theme.secondary)
                .frame(width: 92, alignment: .leading)
            value
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.text)
        .monospacedDigit()
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }
}

/// One thing in a list: what it is, what it is made of, and what can be done to it.
struct ListRow<Actions: View>: View {
    let symbol: String
    var tint: Color?
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            Spacer(minLength: 12)
            HStack(spacing: 8) { actions }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 52)
        .background(isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
    }
}

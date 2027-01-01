import SwiftUI

/// How large a disk will be: a bar to drag over what its storage has left, and the exact figure.
struct DiskSizeField: View {
    /// In GiB.
    @Binding var size: Int
    let scale: SizeScale
    /// The name of the storage.
    let storage: String

    var body: some View {
        let remainder = scale.remainder(after: size)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                NumberEntry(title: "Taille", value: $size, unit: "Go", range: scale.smallest...131_072)
                    .frame(width: 108)
                StepButtons(title: "Taille", value: Binding { Double(size) } set: { size = Int($0) }, step: 1, range: Double(scale.smallest)...131_072)
                if scale.current > 0 {
                    Text("+\(Amount.number(Double(size) - scale.current))\u{00A0}Go")
                        .font(.label)
                        .foregroundStyle(Theme.accent)
                        .padding(.leading, 4)
                }
                Spacer(minLength: 12)
                // A storage may promise more than it has: that is a risk, not a mistake.
                Text(remainder < 0 ? "\(Amount.number(-remainder))\u{00A0}Go de plus que ce qu’il reste sur \(storage)" : "Il restera \(Amount.number(remainder.rounded()))\u{00A0}Go sur \(storage)")
                    .font(.text)
                    .foregroundStyle(remainder < 0 ? Theme.warning : Theme.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
            SizeBar(size: $size, scale: scale)
        }
    }
}

/// What there is, what is added, and what is left, in strokes. The handle is the size.
private struct SizeBar: View {
    @Binding var size: Int
    let scale: SizeScale
    @State private var width = 1.0

    private static let height = 30.0

    var body: some View {
        let end = scale.share(of: Double(size))
        let handle = handle(at: end)
        StrokeStrip { index, _ in
            let x = Double(index) * StrokeStrip.pitch
            // The handle stands in a gap, as wide on both sides.
            if (-7.5..<5).contains(x - handle) { return .clear }
            return x < scale.share(of: scale.current) * width ? Metric.disk.color : x < end * width ? Theme.accent : Theme.track
        }
        .frame(height: Self.height)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(Theme.ink)
                .frame(width: 5, height: Self.height + 10)
                .offset(x: handle - 2.5)
        }
        .frame(height: Self.height + 10)
        .contentShape(.rect)
        .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
        .gesture(DragGesture(minimumDistance: 0).onChanged { size = scale.size(at: $0.location.x, over: width) })
        .pointerStyle(.columnResize)
        .accessibilityElement()
        .accessibilityLabel("Taille")
        .accessibilityValue("\(size)\u{00A0}Go")
        .accessibilityAdjustableAction { direction in
            let step = scale.step(over: width) * (direction == .increment ? 1 : -1)
            size = min(scale.largest, max(scale.smallest, size + step))
        }
    }

    /// Inside the bar, even at its ends.
    private func handle(at share: Double) -> Double { min(width - 2.5, max(2.5, share * width)) }
}

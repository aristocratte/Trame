import SwiftUI

/// What arrives on the left, the wall, and what goes on to the right: a row for what the rules are about, one for the rest.
struct WallPicture: View {
    let isOn: Bool
    let passage: Passage
    /// Symbols of what is at each end.
    let ends: (from: String, to: String)

    var body: some View {
        HStack(spacing: 12) {
            end(ends.from)
            VStack(spacing: 9) {
                if isOn, passage.exceptions > 0 {
                    StrokeRow(verdict: passage.rest == .accept ? .ignore : .accept).transition(.opacity)
                }
                StrokeRow(verdict: isOn ? passage.rest : .accept)
            }
            .overlay {
                GeometryReader { space in
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 4, height: space.size.height + 14)
                        .offset(x: Strokes(width: space.size.width).wallEdge, y: -7)
                        .opacity(isOn ? 1 : 0)
                }
            }
            end(ends.to)
        }
        .frame(height: 44)
        .animation(Motion.layout, value: isOn)
        .animation(Motion.layout, value: passage)
        .accessibilityHidden(true)
    }

    private func end(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.secondary)
            .frame(width: 18)
    }
}

/// Where the strokes of a row stand, the same as those of every gauge.
nonisolated struct Strokes {
    static let (width, pitch) = (2.5, 5.0)
    let count: Int
    /// The stroke whose place the wall takes.
    let wall: Int

    init(width: Double) {
        count = max(1, Int((width + Self.pitch - Self.width) / Self.pitch))
        wall = Int((Double(count) * 0.62).rounded())
    }

    var wallEdge: Double { Double(wall) * Self.pitch - (4 - Self.width) / 2 }
}

/// A row on its way: it goes on, dies before the wall, or is sent back by it.
private struct StrokeRow: View, @MainActor Animatable {
    /// How far it goes past the wall, 0 to 1.
    private var passing: Double
    private var fading: Double
    private var refused: Double

    init(verdict: Verdict) {
        passing = verdict == .accept ? 1 : 0
        fading = verdict == .ignore ? 1 : 0
        refused = verdict == .refuse ? 1 : 0
    }

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(passing, AnimatablePair(fading, refused)) }
        set { (passing, fading, refused) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    var body: some View {
        Canvas { context, size in
            let strokes = Strokes(width: size.width)
            for index in 0..<strokes.count {
                var (height, color) = (size.height, Metric.network.color)
                let distance = Double(strokes.wall - index)
                if distance > 0 {
                    height *= 1 - fading * max(0, 1 - distance / 9)
                    if distance < 6 { color = color.mix(with: Theme.danger, by: refused) }
                } else if -distance > passing * Double(strokes.count - strokes.wall) {
                    color = Theme.track
                }
                let stroke = CGRect(x: Double(index) * Strokes.pitch, y: (size.height - height) / 2, width: Strokes.width, height: height)
                context.fill(Path(roundedRect: stroke, cornerRadius: 1), with: .color(color))
            }
        }
        .frame(height: 10)
    }
}

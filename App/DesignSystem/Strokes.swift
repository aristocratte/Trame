import SwiftUI

/// A row of thin strokes, as many as there is room for, each of its own colour: `Ticks`, for what is not a plain share.
struct StrokeStrip: View {
    /// From the rank of a stroke, and how many there are.
    let color: (_ index: Int, _ count: Int) -> Color

    nonisolated static let pitch = 5.0
    private nonisolated static let width = 2.5

    nonisolated static func count(in room: Double) -> Int {
        max(1, Int((room + pitch - width) / pitch))
    }

    var body: some View {
        Canvas { context, size in
            let count = Self.count(in: size.width)
            for index in 0..<count {
                let stroke = CGRect(x: Double(index) * Self.pitch, y: 0, width: Self.width, height: size.height)
                context.fill(Path(roundedRect: stroke, cornerRadius: 1), with: .color(color(index, count)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A gauge for work in progress.
struct WorkStrokes: View {
    /// 0 to 1. `nil` when nobody knows: strokes then go by.
    let share: Double?
    /// `nil`: all there is.
    var height: CGFloat? = 10

    /// Seconds from one end to the other.
    private static let turn = 2.4

    var body: some View {
        Group {
            if let share {
                StrokeStrip { index, count in index < Int((share * Double(count)).rounded()) ? Theme.accent : Theme.track }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    let moment = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.turn) / Self.turn
                    StrokeStrip { index, count in
                        let length = Double(count) * 0.22
                        let head = moment * (Double(count) + length)
                        return (head - length..<head).contains(Double(index)) ? Theme.accent : Theme.track
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(share.map(Amount.percent) ?? "En cours")
    }
}

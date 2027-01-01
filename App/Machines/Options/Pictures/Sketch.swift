import SwiftUI

/// What the pictures of the cards are drawn with: the greys of the interface, one strong line, and a touch that turns orange in the card that is chosen.
nonisolated enum Sketch {
    /// The body of a thing: a screen, a board.
    static let body = Theme.track
    /// What shows something: a screen that is on, a sheet.
    static let face = Theme.block
    /// A window on a face.
    static let window = Theme.control
    static let faint = Theme.track
    static let middle = Theme.muted
    /// Where the eye goes first. Once a picture.
    static let strong = Theme.ink

    static func touch(_ isChosen: Bool) -> Color { isChosen ? Theme.accent : Theme.muted }
}

/// Words nobody has to read.
struct SketchLine: View {
    let width: Double
    var color = Sketch.faint
    var height = 3.0

    var body: some View {
        Capsule().fill(color).frame(width: width, height: height)
    }
}

/// A dot, a strong line, and what follows: a window, a message, anything that talks.
struct SketchText: View {
    let touch: Color
    var title = 16.0
    var lines: [Double] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3.5) {
                Circle().fill(touch).frame(width: 4, height: 4)
                SketchLine(width: title, color: Sketch.strong)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { SketchLine(width: $1) }
        }
    }
}

/// A screen, on its foot when it stands on a desk.
struct SketchScreen<Content: View>: View {
    let width: Double
    let height: Double
    var hasFoot = true
    var alignment = Alignment.center
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .overlay(alignment: alignment) { content }
                .frame(width: width, height: height)
                .background(Sketch.face)
                .clipShape(.rect(cornerRadius: 3))
                .padding(3)
                .background(Sketch.body, in: .rect(cornerRadius: 6))
            if hasFoot {
                Rectangle().fill(Sketch.body).frame(width: width * 0.12, height: width * 0.06)
                Capsule().fill(Sketch.body).frame(width: width * 0.36, height: 3)
            }
        }
    }
}

/// What waits for something to be typed: `>` or `#`, and the place where it will go.
struct SketchPrompt: View {
    let touch: Color
    var isRoot = false

    var body: some View {
        HStack(spacing: 4) {
            Group {
                if isRoot { Hash() } else { Chevron() }
            }
            .frame(width: 6, height: 9)
            RoundedRectangle(cornerRadius: 1).fill(touch).frame(width: 5, height: 9)
        }
    }

    private struct Chevron: View {
        var body: some View {
            Path { path in
                path.move(to: CGPoint(x: 1, y: 1))
                path.addLine(to: CGPoint(x: 5, y: 4.5))
                path.addLine(to: CGPoint(x: 1, y: 8))
            }
            .stroke(Sketch.strong, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        }
    }

    private struct Hash: View {
        var body: some View {
            Path { path in
                for y in [3.0, 6.0] {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: 6, y: y))
                }
                for x in [2.25, 5.0] {
                    path.move(to: CGPoint(x: x, y: 0.75))
                    path.addLine(to: CGPoint(x: x - 1.25, y: 8.25))
                }
            }
            .stroke(Sketch.strong, style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
        }
    }
}

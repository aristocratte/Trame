import SwiftUI

/// A piece of what this machine gets: full as far as it already has it, in strokes beyond, for its next start.
struct OwnPiece: View {
    let name: String?
    let color: Color
    /// What can be read on it.
    let ink: Color
    /// Counted from the left of the piece.
    let held: Double
    let width: Double

    var body: some View {
        ZStack {
            color.mix(with: Theme.block, by: 0.82)
            Hatching(color: color, thickness: 2)
        }
        .overlay(alignment: .leading) {
            color
                .frame(width: min(width, max(0, held)))
                .overlay(alignment: .leading) {
                    if let name { NameIfRoom(name: name, font: .label, color: ink, inset: 14) }
                }
        }
        .frame(width: width)
        .clipShape(.rect(cornerRadius: 4))
    }
}

/// Another machine: only what it takes, and its name when there is room for it.
struct NeighbourPiece: View {
    let name: String
    let description: String

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Theme.control)
            .overlay(alignment: .leading) { NameIfRoom(name: name, font: .small, color: Theme.secondary, inset: 10) }
            .help(description)
    }
}

private struct NameIfRoom: View {
    let name: String
    let font: Font
    let color: Color
    let inset: Double

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name)
                .font(font)
                .foregroundStyle(color)
                .fixedSize()
                .padding(.horizontal, inset)
            Color.clear
        }
    }
}

/// Thin strokes on the slant: a place that nobody has taken.
struct Hatching: View {
    let color: Color
    var thickness = 1.0

    var body: some View {
        Canvas { context, size in
            var strokes = Path()
            for x in stride(from: -size.height, to: size.width, by: 7) {
                strokes.move(to: CGPoint(x: x, y: size.height))
                strokes.addLine(to: CGPoint(x: x + size.height, y: 0))
            }
            context.stroke(strokes, with: .color(color), lineWidth: thickness)
        }
        .accessibilityHidden(true)
    }
}

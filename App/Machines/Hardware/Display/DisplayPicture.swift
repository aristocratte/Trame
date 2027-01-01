import SwiftUI

/// What the person in front of the console will see.
struct DisplayPicture: View {
    let display: VirtualDisplay
    let isChosen: Bool

    private var touch: Color { Sketch.touch(isChosen) }

    var body: some View {
        switch display {
        case .standard:
            SketchScreen(width: 66, height: 50) { window(44, 32, lines: [30, 22]) }
        case .virtio:
            SketchScreen(width: 102, height: 50) {
                HStack(spacing: 4) {
                    window(52, 34, lines: [38, 28])
                    pane(34, 34, lines: [22, 16, 20])
                }
            }
        case .virgl:
            SketchScreen(width: 102, height: 50) { Cube(touch: touch).frame(width: 34, height: 38) }
        case .spice(let screens):
            Desk(screens: screens, touch: touch)
        case .vmware:
            VStack(spacing: 0) {
                titleBar(94)
                window(56, 30, lines: [40]).frame(width: 94, height: 48).background(Sketch.face)
            }
            .clipShape(.rect(cornerRadius: 6))
        case .cirrus:
            Tube(touch: touch)
        case .serial:
            VStack(alignment: .leading, spacing: 6) {
                SketchLine(width: 40)
                SketchLine(width: 62)
                SketchPrompt(touch: touch)
            }
            .padding(12)
            .frame(width: 102, height: 58, alignment: .topLeading)
            .background(Sketch.face, in: .rect(cornerRadius: 6))
        case .absent:
            Missing()
        }
    }

    private func window(_ width: Double, _ height: Double, lines: [Double]) -> some View {
        SketchText(touch: touch, lines: lines)
            .padding(6)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(Sketch.window, in: .rect(cornerRadius: 3))
    }

    private func pane(_ width: Double, _ height: Double, lines: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines, id: \.self) { SketchLine(width: $0) }
        }
        .padding(6)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Sketch.window, in: .rect(cornerRadius: 3))
    }

    private func titleBar(_ width: Double) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in Circle().fill(Sketch.middle).frame(width: 3, height: 3) }
        }
        .padding(.horizontal, 6)
        .frame(width: width, height: 11, alignment: .leading)
        .background(Sketch.body)
    }
}

/// As many screens as there are, each smaller when there are more, and one pointer that goes from one to the next.
private struct Desk: View {
    let screens: Int
    let touch: Color

    private var width: Double {
        switch screens {
        case ...1: 78
        case 2: 52
        case 3: 34
        default: 24
        }
    }

    private var pointer: Double { 5 + width / 8 }

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<screens, id: \.self) { index in
                SketchScreen(width: width, height: (width * 0.64).rounded()) {
                    if index == 0 {
                        Pointer().fill(touch).frame(width: pointer * 0.68, height: pointer)
                    } else {
                        SketchLine(width: width * 0.4)
                    }
                }
            }
        }
    }
}

private struct Pointer: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let corners: [(Double, Double)] = [(0, 0), (0, 0.84), (0.27, 0.65), (0.47, 1), (0.7, 0.91), (0.5, 0.58), (0.92, 0.55)]
        return Path { path in
            path.addLines(corners.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
    }
}

/// Something solid, lit from the top left.
private struct Cube: View {
    let touch: Color

    var body: some View {
        GeometryReader { geometry in
            let (x, y) = (geometry.size.width / 2, geometry.size.height / 2)
            let side = y
            let across = side * 0.866
            let middle = CGPoint(x: x, y: y)
            face([CGPoint(x: x, y: y - side), CGPoint(x: x + across, y: y - side / 2), middle, CGPoint(x: x - across, y: y - side / 2)]).fill(touch)
            face([CGPoint(x: x - across, y: y - side / 2), middle, CGPoint(x: x, y: y + side), CGPoint(x: x - across, y: y + side / 2)])
                .fill(Sketch.body.mix(with: Sketch.middle, by: 0.35))
            face([CGPoint(x: x + across, y: y - side / 2), middle, CGPoint(x: x, y: y + side), CGPoint(x: x + across, y: y + side / 2)]).fill(Sketch.body)
        }
    }

    private func face(_ corners: [CGPoint]) -> Path {
        Path { path in
            path.addLines(corners)
            path.closeSubpath()
        }
    }
}

/// A screen from the time of this card.
private struct Tube: View {
    let touch: Color

    var body: some View {
        VStack(spacing: 2) {
            VStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    SketchLine(width: 20, color: Sketch.strong)
                    SketchLine(width: 30)
                    SketchLine(width: 24)
                }
                .padding(7)
                .frame(width: 58, height: 40, alignment: .topLeading)
                .background(Sketch.face, in: .rect(cornerRadius: 8))
                HStack(spacing: 3) {
                    SketchLine(width: 8, color: Sketch.middle, height: 2)
                    Circle().fill(touch).frame(width: 3, height: 3)
                }
                .frame(width: 56, alignment: .trailing)
            }
            .padding(.init(top: 6, leading: 6, bottom: 4, trailing: 6))
            .background(Sketch.body, in: .rect(cornerRadius: 9))
            Capsule().fill(Sketch.body).frame(width: 44, height: 4)
        }
    }
}

/// The place of a screen.
private struct Missing: View {
    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Sketch.body, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .frame(width: 84, height: 54)
            Rectangle().fill(.clear).frame(width: 10, height: 5)
            Capsule().fill(Sketch.body).frame(width: 28, height: 3)
        }
    }
}

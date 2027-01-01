import SwiftUI

/// The desktop of each kind of system, on the same screen.
struct SystemPicture: View {
    let family: SystemFamily
    let isChosen: Bool

    private var touch: Color { Sketch.touch(isChosen) }

    var body: some View {
        SketchScreen(width: 104, height: 58, hasFoot: false) {
            switch family {
            case .linux: linux
            case .windows: windows
            case .solaris: solaris
            case .other: other
            }
        }
    }

    private var linux: some View {
        VStack(spacing: 0) {
            SketchLine(width: 12, color: Sketch.middle, height: 2)
                .frame(width: 104, height: 7)
                .background(Sketch.body)
            HStack(spacing: 6) {
                VStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 1.5).fill(Sketch.body).frame(width: 6, height: 6) }
                }
                VStack(alignment: .leading, spacing: 5) {
                    SketchLine(width: 34)
                    SketchLine(width: 48)
                    SketchPrompt(touch: touch)
                }
                .padding(7)
                .frame(width: 78, height: 39, alignment: .topLeading)
                .background(Sketch.window, in: .rect(cornerRadius: 3))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var windows: some View {
        VStack(spacing: 0) {
            SketchText(touch: Sketch.middle, title: 18, lines: [44, 32])
                .padding(7)
                .frame(width: 66, height: 34, alignment: .topLeading)
                .background(Sketch.window, in: .rect(cornerRadius: 3))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 4) {
                VStack(spacing: 1) {
                    ForEach(0..<2, id: \.self) { _ in
                        HStack(spacing: 1) {
                            ForEach(0..<2, id: \.self) { _ in Rectangle().fill(touch).frame(width: 2.5, height: 2.5) }
                        }
                    }
                }
                ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 1.5).fill(Sketch.middle).frame(width: 6, height: 6) }
            }
            .frame(width: 104, height: 11)
            .background(Sketch.body)
        }
    }

    private var solaris: some View {
        Color.clear.overlay(alignment: .bottom) {
            ZStack {
                ForEach([44.0, 31], id: \.self) { Circle().stroke(Sketch.faint, lineWidth: 3).frame(width: $0 * 2, height: $0 * 2) }
                Circle().fill(touch).frame(width: 36, height: 36)
            }
            // Half of it is under the horizon.
            .frame(height: 0)
        }
    }

    private var other: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { index in Circle().fill(index == 1 ? touch : Sketch.faint).frame(width: 7, height: 7) }
        }
    }
}

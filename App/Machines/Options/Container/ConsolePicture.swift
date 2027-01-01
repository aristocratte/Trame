import SwiftUI

/// Where the console of a container lands.
nonisolated enum ConsoleMode: String, CaseIterable, Sendable {
    case terminal = "tty", console, shell

    var title: String {
        switch self {
        case .terminal: "Terminal"
        case .console: "Console"
        case .shell: "Shell"
        }
    }
}

struct ConsolePicture: View {
    let mode: ConsoleMode
    let isChosen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            switch mode {
            // Somebody has to sign in.
            case .terminal:
                SketchLine(width: 52)
                HStack(spacing: 4) {
                    SketchLine(width: 24, color: Sketch.strong)
                    cursor
                }
            // Everything the system says while it starts.
            case .console:
                ForEach([46.0, 60, 38], id: \.self) { width in
                    HStack(spacing: 4) {
                        Circle().fill(Sketch.middle).frame(width: 4, height: 4)
                        SketchLine(width: width)
                    }
                }
                HStack(spacing: 4) {
                    Circle().fill(Sketch.touch(isChosen)).frame(width: 4, height: 4)
                    SketchLine(width: 30, color: Sketch.strong)
                }
            // Already inside, as root.
            case .shell:
                SketchPrompt(touch: Sketch.touch(isChosen), isRoot: true)
            }
        }
        .padding(12)
        .frame(width: 104, height: 58, alignment: .topLeading)
        .background(Sketch.face, in: .rect(cornerRadius: 6))
    }

    private var cursor: some View {
        RoundedRectangle(cornerRadius: 1).fill(Sketch.touch(isChosen)).frame(width: 5, height: 9)
    }
}

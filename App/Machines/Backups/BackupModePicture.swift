import ProxmoxKit
import SwiftUI

/// What the machine does, from left to right, while the copy under it is made.
struct BackupModePicture: View {
    let mode: BackupOptions.Mode
    let kind: Machine.Kind

    private enum Pulse {
        case on, paused, off
    }

    private static let count = 24
    /// While these strokes last, the copy is being made.
    private static let copy = 6..<19
    private static let heights = [0.55, 0.8, 0.45, 0.95, 0.65, 0.85, 0.5, 0.75]

    var body: some View {
        Canvas { context, size in
            let (pitch, stroke) = (6.0, 3.0)
            let left = (size.width - Double(Self.count) * pitch + pitch - stroke) / 2
            let (floor, ceiling) = (size.height * 0.62, 24.0)
            for index in 0..<Self.count {
                let pulse = pulse(at: index)
                let height = pulse == .on ? ceiling * Self.heights[index % Self.heights.count] : 4
                let shape = CGRect(x: left + Double(index) * pitch, y: floor - height, width: stroke, height: height)
                let color = switch pulse {
                case .on: Theme.good
                case .paused: Theme.warning
                case .off: Theme.track
                }
                context.fill(Path(roundedRect: shape, cornerRadius: 1.5), with: .color(color))
            }
            let bar = CGRect(
                x: left + Double(Self.copy.lowerBound) * pitch, y: floor + 9, width: Double(Self.copy.count) * pitch - pitch + stroke, height: 5
            )
            context.fill(Path(roundedRect: bar, cornerRadius: 2.5), with: .color(Theme.accent))
        }
    }

    private func pulse(at index: Int) -> Pulse {
        let start = Self.copy.lowerBound
        return switch mode {
        case .snapshot: .on
        case .suspend: (start..<start + 4).contains(index) ? .paused : .on
        // A virtual machine starts again as soon as the copy has begun, a container only once it is over.
        case .stop: (kind == .container ? start - 1..<Self.copy.upperBound + 1 : start - 1..<start + 5).contains(index) ? .off : .on
        }
    }
}

extension BackupOptions.Mode {
    /// Completes « Pendant la copie, la machine… »
    var title: String {
        switch self {
        case .snapshot: "Continue"
        case .suspend: "Fait une pause"
        case .stop: "S’éteint"
        }
    }

    func help(for kind: Machine.Kind) -> String {
        switch self {
        case .snapshot: "Mode snapshot\u{00A0}: aucune interruption"
        case .suspend: "Mode suspend\u{00A0}: la machine est figée un moment"
        case .stop:
            kind == .container
                ? "Mode stop\u{00A0}: la copie la plus sûre, le conteneur est éteint jusqu’à la fin"
                : "Mode stop\u{00A0}: la copie la plus sûre, la machine redémarre dès que la copie a commencé"
        }
    }
}

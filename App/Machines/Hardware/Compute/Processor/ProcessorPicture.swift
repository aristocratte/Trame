import SwiftUI

/// A processor on its board, seen from above. The more of it is lit, the more of its instructions a machine is given.
struct ProcessorPicture: View {
    enum Content: Equatable {
        /// Out of four rows. All of them: the real one, down to its board.
        case level(Int)
        /// Many names to choose from.
        case list
    }

    let content: Content
    let isChosen: Bool

    var body: some View {
        Canvas { context, size in
            let touch = isChosen ? Theme.accent : Theme.secondary
            let isWhole = content == .level(4)
            let chip = CGRect(x: size.width / 2 - 25, y: size.height / 2 - 25, width: 50, height: 50)

            // The board: a lane from each pin, that stops on a dot.
            for (index, reach) in [0.62, 0.36, 0.48, 0.78].enumerated() {
                let y = chip.minY + 11 + Double(index) * 9.33
                for side in [-1.0, 1.0] {
                    let start = side < 0 ? chip.minX : chip.maxX
                    let end = start + side * max(14, (size.width / 2 - 25) * (side < 0 ? reach : 1.14 - reach))
                    var lane = Path()
                    lane.move(to: CGPoint(x: start, y: y))
                    lane.addLine(to: CGPoint(x: end, y: y))
                    let color = isWhole && isChosen ? touch.mix(with: Theme.page, by: 0.62) : Theme.control
                    context.stroke(lane, with: .color(color), lineWidth: 1.5)
                    context.fill(Path(ellipseIn: CGRect(x: end - 2.5, y: y - 2.5, width: 5, height: 5)), with: .color(color))
                }
                for edge in [chip.minY - 5, chip.maxY] {
                    context.fill(Path(CGRect(x: chip.minX + 9.5 + Double(index) * 9.33, y: edge, width: 3, height: 5)), with: .color(Theme.control))
                }
            }
            context.fill(Path(roundedRect: chip, cornerRadius: 9), with: .color(Theme.track))

            switch content {
            case .level(let rows):
                for row in 0..<4 {
                    for column in 0..<4 {
                        let cell = CGRect(x: chip.minX + 8 + Double(column) * 9, y: chip.maxY - 15 - Double(row) * 9, width: 7, height: 7)
                        context.fill(Path(roundedRect: cell, cornerRadius: 1.5), with: .color(row < rows ? touch : Theme.block))
                    }
                }
            case .list:
                for (row, length) in [22.0, 16, 25, 19].enumerated() {
                    let y = chip.minY + 11 + Double(row) * 8.5
                    context.fill(Path(ellipseIn: CGRect(x: chip.minX + 9, y: y - 0.5, width: 4, height: 4)), with: .color(row == 0 ? touch : Theme.muted))
                    context.fill(Path(roundedRect: CGRect(x: chip.minX + 16, y: y, width: length, height: 3), cornerRadius: 1.5), with: .color(row == 0 ? touch : Theme.muted))
                }
            }
        }
    }
}

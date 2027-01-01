import SwiftUI

/// Something that happened to a machine: its tile on the line, and what there is to say about it.
struct LineageRow<Tile: View, Content: View>: View {
    var lane = 0
    let laneCount: Int
    var arriving: [Lineage.Line] = []
    var leaving: Lineage.Line?
    var passing: [Lineage.Line] = []
    /// How close to the middle of the tile the lines come.
    var reach = Rail.tile / 2 + 6
    /// In a square of 32 points.
    @ViewBuilder let tile: Tile
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            tile
                .frame(width: Rail.tile, height: Rail.tile)
                .padding(.leading, Double(lane) * Rail.pitch)
                .frame(width: Double(laneCount - 1) * Rail.pitch + Rail.tile, alignment: .leading)
            content
                .frame(maxWidth: .infinity, minHeight: Rail.tile, alignment: .leading)
        }
        .padding(.top, Rail.above)
        .padding(.bottom, Rail.below)
        .background { RailLines(lane: lane, arriving: arriving, leaving: leaving, passing: passing, reach: reach) }
    }
}

nonisolated enum Rail {
    static let tile = 32.0
    static let pitch = 44.0
    static let above = 12.0
    static let below = 20.0
    static let turn = 12.0

    static func x(_ lane: Int) -> Double { Double(lane) * pitch + tile / 2 }
    static let y = above + tile / 2
}

/// What ends at the tile, what leaves it, and what only goes by.
private struct RailLines: View {
    let lane: Int
    let arriving: [Lineage.Line]
    let leaving: Lineage.Line?
    let passing: [Lineage.Line]
    let reach: Double

    var body: some View {
        Canvas { context, size in
            let x = Rail.x(lane)
            func draw(_ line: Lineage.Line, _ build: (inout Path) -> Void) {
                context.stroke(Path(build), with: .color(line.isPast ? Theme.muted : Theme.track), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            for line in passing {
                draw(line) { path in
                    path.move(to: CGPoint(x: Rail.x(line.lane), y: 0))
                    path.addLine(to: CGPoint(x: Rail.x(line.lane), y: size.height))
                }
            }
            for line in arriving {
                let start = Rail.x(line.lane)
                draw(line) { path in
                    path.move(to: CGPoint(x: start, y: 0))
                    if line.lane == lane {
                        path.addLine(to: CGPoint(x: x, y: Rail.y - reach))
                    } else {
                        path.addArc(
                            tangent1End: CGPoint(x: start, y: Rail.y), tangent2End: CGPoint(x: x, y: Rail.y), radius: Rail.turn
                        )
                        path.addLine(to: CGPoint(x: x + reach, y: Rail.y))
                    }
                }
            }
            if let leaving {
                draw(leaving) { path in
                    path.move(to: CGPoint(x: x, y: Rail.y + reach))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

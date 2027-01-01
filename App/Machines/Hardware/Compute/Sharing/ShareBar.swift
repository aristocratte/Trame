import AppKit
import SwiftUI

/// A whole host on one line: what this machine has of it, what nobody has, and what the others have been given.
/// Pulling the edge gives more or takes back.
struct ShareBar: View {
    let supply: HostSupply
    let machine: String
    @Binding var part: HostPart

    /// What the hand has taken hold of, from the first move to the last.
    private struct Hold {
        let handle: Handle
        /// From the pointer to the handle: a pull that starts beside it does not make it jump.
        let offset: Double
        let span: Double

        enum Handle {
            case edge, guarantee
        }
    }

    @State private var hold: Hold?
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private static let height = 42.0
    /// `Theme.warning` is made to be read: as large as a piece of the bar, it is brown in the light.
    private static let amber = Color(light: 0xE7A93A, dark: 0xE5B344)
    private static let onAmber = Color(light: 0x2A1B02, dark: 0x1D0A02)

    var body: some View {
        GeometryReader { geometry in
            if let layout = BarLayout(supply: supply, part: part, width: geometry.size.width, span: hold?.span) {
                VStack(alignment: .leading, spacing: 7) {
                    bar(layout)
                    BarScale(marks: layout.marks, width: layout.width)
                }
            }
        }
        .frame(height: Self.height + 7 + BarScale.height)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand(perform: step)
        .accessibilityElement()
        .accessibilityLabel(supply.good.metric.title)
        .accessibilityValue(supply.good.spoken(part.amount))
        .accessibilityAdjustableAction { step($0 == .increment ? .right : .left) }
    }

    private func bar(_ layout: BarLayout) -> some View {
        ZStack(alignment: .leading) {
            strokes(Theme.track, over: layout.free)
            strokes(supply.good.metric.color.mix(with: Theme.block, by: 0.4), over: layout.leaving)
            ForEach(layout.neighbours) { neighbour in
                NeighbourPiece(name: neighbour.name, description: "\(neighbour.shares.map(\.name).joined(separator: ", ")) : \(supply.good.spoken(neighbour.amount))")
                    .frame(width: neighbour.stretch.width)
                    .offset(x: neighbour.stretch.start)
            }
            let pieces = layout.pieces
            ForEach(pieces) { piece in
                OwnPiece(
                    name: piece.id == pieces.first?.id ? machine : nil, color: color(of: piece.kind), ink: [.excess, .beyond].contains(piece.kind) ? Self.onAmber : Theme.onAccent,
                    held: part.held < part.amount ? layout.x(of: part.held) - piece.stretch.start : .infinity, width: piece.stretch.width
                )
                .offset(x: piece.stretch.start)
            }
        }
        .frame(width: layout.width, height: Self.height, alignment: .leading)
        .clipShape(.rect(cornerRadius: Radius.tile))
        // Apart from the pieces, which would grow as tall as the handles.
        .overlay(alignment: .leading) {
            if let guaranteed = part.guaranteed { handle(.guarantee, at: layout.x(of: guaranteed), height: 26, width: 3.5) }
        }
        .overlay(alignment: .leading) { handle(.edge, at: layout.edge, height: Self.height + 8, width: 5) }
        .contentShape(.rect.inset(by: -5))
        .pointerStyle(.columnResize)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .gesture(pull(layout))
    }

    private func strokes(_ color: Color, over stretch: BarLayout.Stretch?) -> some View {
        Hatching(color: color)
            .mask(alignment: .leading) {
                if let stretch { RoundedRectangle(cornerRadius: 4).frame(width: stretch.width).offset(x: stretch.start) }
            }
    }

    private func handle(_ handle: Hold.Handle, at x: Double, height: Double, width: Double) -> some View {
        let isHeld = hold?.handle == handle || handle == .edge && isFocused
        return Capsule()
            .fill(Theme.ink)
            .frame(width: isHovered || isHeld ? width + 1.5 : width, height: isHeld ? height + 4 : height)
            .frame(width: 13)
            .offset(x: x - 6.5)
            .animation(Motion.hover, value: isHeld)
    }

    private func color(of piece: BarLayout.Piece.Kind) -> Color {
        switch piece {
        case .kept: supply.good.metric.color
        case .lent: supply.good.metric.color.mix(with: Theme.block, by: 0.5)
        case .excess, .beyond: Self.amber
        }
    }

    private func pull(_ layout: BarLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                isFocused = true
                guard hold != nil || abs(drag.translation.width) > 2 else { return }
                let hold = hold ?? grab(from: drag.startLocation.x, on: layout)
                self.hold = hold
                move(hold.handle, to: layout.amount(at: drag.location.x + hold.offset), of: layout)
            }
            .onEnded { drag in
                // A mere click may take what nobody has. Anything else, that somebody would lose, has to be pulled.
                if hold == nil, let free = layout.free, (free.start...max(free.start, free.end)).contains(drag.location.x) {
                    move(.edge, to: layout.amount(at: drag.location.x), of: layout)
                }
                withAnimation(Motion.state) { hold = nil }
            }
    }

    private func grab(from x: Double, on layout: BarLayout) -> Hold {
        let edge = layout.x(of: part.amount)
        if let guaranteed = part.guaranteed {
            let mark = layout.x(of: guaranteed)
            if abs(x - mark) < 12, abs(x - mark) < abs(x - edge) { return Hold(handle: .guarantee, offset: mark - x, span: layout.span) }
        }
        return Hold(handle: .edge, offset: edge - x, span: layout.span)
    }

    private func move(_ handle: Hold.Handle, to wanted: Double, of layout: BarLayout) {
        var next = part
        switch handle {
        case .edge: next.pull(to: wanted, on: supply, upTo: layout.span)
        case .guarantee: next.guarantee(wanted, on: supply)
        }
        guard next != part else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(Motion.hover) { part = next }
    }

    private func step(_ direction: MoveCommandDirection) {
        withAnimation(Motion.state) {
            switch direction {
            case .right, .up: part.step(.more, on: supply)
            case .left, .down: part.step(.less, on: supply)
            @unknown default: break
            }
        }
    }
}

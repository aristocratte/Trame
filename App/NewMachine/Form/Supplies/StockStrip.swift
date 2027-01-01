import AppKit
import SwiftUI

/// All there is of something, in strokes: what this machine takes, what is left, what the others have. The edge is pulled, or moved with the arrows.
struct StockStrip<Supply: Stock>: View {
    let title: String
    let stock: Supply
    let color: Color
    @Binding var part: Supply.Part

    /// What the hand has taken hold of, from the first move to the last.
    private struct Hold {
        /// From the pointer to the edge: a pull that starts beside it does not make it jump.
        let offset: Double
        let span: Double
    }

    @State private var hold: Hold?
    @State private var width = 0.0
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private static var height: Double { 18 }
    /// The handle stands out on both sides.
    private static var overhang: Double { 4 }

    var body: some View {
        let layout = stock.strip(for: part, width: width, span: hold?.span)
        let isHeld = hold != nil || isFocused
        ZStack(alignment: .leading) {
            if let layout {
                StripStrokes(layout: layout, color: color).frame(height: Self.height)
                Capsule()
                    .fill(Theme.ink)
                    .frame(width: StripLayout.handleWidth, height: Self.height + 2 * (isHeld || isHovered ? Self.overhang : Self.overhang - 2))
                    .offset(x: layout.handle - StripLayout.handleWidth / 2)
                    .animation(Motion.hover, value: isHeld)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height + 2 * Self.overhang)
        .contentShape(.rect)
        .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
        .pointerStyle(.columnResize)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .gesture(pull(layout), isEnabled: layout != nil)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand { direction in
            switch direction {
            case .right, .up: step(.more)
            case .left, .down: step(.less)
            @unknown default: break
            }
        }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(stock.figure(of: part).number) \(stock.figure(of: part).unit)")
        .accessibilityAdjustableAction { step($0 == .increment ? .more : .less) }
    }

    private func step(_ direction: HostPart.Direction) {
        withAnimation(Motion.state) { part = stock.step(part, direction) }
    }

    private func pull(_ layout: StripLayout?) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                isFocused = true
                guard let layout, hold != nil || abs(drag.translation.width) > 2 else { return }
                let hold = hold ?? Hold(offset: layout.x(of: layout.own) - drag.startLocation.x, span: layout.span)
                self.hold = hold
                move(to: drag.location.x + hold.offset, on: layout)
            }
            .onEnded { drag in
                // A mere click takes no more than what is left. What the others have has to be pulled.
                if let layout, hold == nil, drag.location.x <= layout.x(of: layout.limit) { move(to: drag.location.x, on: layout) }
                withAnimation(Motion.state) { hold = nil }
            }
    }

    private func move(to x: Double, on layout: StripLayout) {
        let next = stock.pull(part, to: x, on: layout)
        guard next != part else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(Motion.hover) { part = next }
    }
}

/// They light up one after the other when the edge goes from one place to the next.
private struct StripStrokes: View, @MainActor Animatable {
    var layout: StripLayout
    let color: Color

    var animatableData: Double {
        get { layout.own }
        set { layout = layout.taking(newValue) }
    }

    /// Taken, and by somebody else: fainter than what is set here.
    private static let others = Theme.muted.mix(with: Theme.track, by: 0.55)

    var body: some View {
        StrokeStrip { index, _ in
            switch layout.part(at: Double(index) * StrokeStrip.pitch) {
            case .own: color
            case .excess: Theme.warning
            case .free: Theme.track
            case .others: Self.others
            case nil: .clear
            }
        }
    }
}

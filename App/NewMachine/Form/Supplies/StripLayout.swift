/// Where everything stands on a strip of strokes that is a whole host, or a whole storage.
///
/// As on the bars of the hardware page: this machine from the left, what the others have against the right edge, what nobody has in between.
nonisolated struct StripLayout: Equatable, Sendable {
    /// What this machine takes.
    private(set) var own: Double
    /// How far it can go before it takes what the others have.
    let limit: Double
    let width: Double
    /// What the whole width stands for: all there is, or this machine when it alone asks for more.
    let span: Double

    enum Part: Equatable, Sendable {
        case own
        /// For this machine as well, but somebody else has been given it too, or nobody has it.
        case excess
        case free
        case others
    }

    static let handleWidth = 5.0
    /// Between a stroke and the middle of the handle, on both sides.
    private static let gap = 5.0
    private static let stroke = StrokeStrip.pitch / 2

    /// - Parameter span: what the width stood for when the pull began, so that nothing moves under the pointer.
    init?(own: Double, of total: Double, beside others: Double, width: Double, span: Double? = nil) {
        guard total > 0, width > 0 else { return nil }
        (self.own, self.width) = (own, width)
        limit = max(0, total - others)
        self.span = max(span ?? 0, total, own)
    }

    /// On its way from one amount to another.
    func taking(_ amount: Double) -> StripLayout {
        var layout = self
        layout.own = amount
        return layout
    }

    func x(of amount: Double) -> Double { min(1, max(0, amount / span)) * width }

    func amount(at x: Double) -> Double { x / width * span }

    /// Its middle. Inside the strip, with a stroke before it: something is always more than nothing.
    var handle: Double {
        min(width - Self.handleWidth / 2, max(Self.stroke + Self.gap + 1, x(of: own)))
    }

    /// What a stroke stands for, from where it begins. `nil` where the handle needs room.
    func part(at stroke: Double) -> Part? {
        if stroke + Self.stroke + Self.gap > handle, stroke < handle + Self.gap { return nil }
        let middle = stroke + Self.stroke / 2
        if middle > handle { return middle < x(of: limit) ? .free : .others }
        guard own > limit else { return .own }
        // However little it is too much, the last stroke says so.
        let last = handle - Self.gap - Self.stroke - StrokeStrip.pitch
        return middle < min(x(of: limit), last + Self.stroke / 2) ? .own : .excess
    }
}

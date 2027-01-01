/// Lit while something happens, then on and off.
struct Blink {
    static let period = 0.56

    /// The last time the person typed or the cursor moved, in seconds.
    var start = 0.0

    func isLit(at now: Double) -> Bool { Int(max(now - start, 0) / Self.period) % 2 == 0 }

    /// How long until it changes.
    func rest(at now: Double) -> Double { Self.period - max(now - start, 0).truncatingRemainder(dividingBy: Self.period) }
}

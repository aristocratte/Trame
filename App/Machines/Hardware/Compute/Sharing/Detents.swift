/// The amounts one lands on when dragging or stepping.
nonisolated struct Detents: Equatable, Sendable {
    private struct Rung: Equatable, Sendable {
        let limit: Double
        let step: Double
    }

    private let rungs: [Rung]
    /// Past the last rung.
    private let widest: Double

    static func every(_ step: Double) -> Detents {
        Detents(rungs: [], widest: step)
    }

    /// Steps that grow with the amount: 128 Mo up to 1 Go, 256 up to 4, 512 up to 16, then whole Go. Never less than a page.
    static func memory(by page: Double) -> Detents {
        let (mebibyte, gibibyte) = (Double(MemoryText.mebibyte), Double(MemoryText.gibibyte))
        return Detents(
            rungs: [(1, 128), (4, 256), (16, 512)].map { Rung(limit: $0.0 * gibibyte, step: max(page, $0.1 * mebibyte)) },
            widest: max(page, gibibyte)
        )
    }

    func nearest(to amount: Double) -> Double {
        let step = step { amount <= $0 }
        return (amount / step).rounded() * step
    }

    /// The closest one that does not go past an end, which seldom falls on one.
    func nearest(to amount: Double, upTo end: Double) -> Double {
        let step = step { end <= $0 }
        return min(nearest(to: amount), (end / step).rounded(.down) * step)
    }

    func next(after amount: Double) -> Double {
        let step = step { amount < $0 }
        return ((amount / step).rounded(.down) + 1) * step
    }

    func previous(before amount: Double) -> Double {
        let step = step { amount <= $0 }
        return max(0, ((amount / step).rounded(.up) - 1) * step)
    }

    private func step(where isWithin: (Double) -> Bool) -> Double {
        rungs.first { isWithin($0.limit) }?.step ?? widest
    }
}

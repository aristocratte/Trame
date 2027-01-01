/// Where a chart stops, and the round figures written on the way up.
nonisolated struct UsageScale: Hashable, Sendable {
    /// From zero to the ceiling.
    let marks: [Double]

    var ceiling: Double { marks.last ?? 1 }

    /// `0, 2, 4, 6 %`. Never under 4 %: a machine at rest has to look at rest.
    static func share(upTo peak: Double) -> UsageScale {
        UsageScale(upTo: min(100, max(4, peak * 100)), by: [1, 2, 5, 10, 20], unit: 0.01)
    }

    /// `0, 2, 4, 6 Ko/s`. Never under 1 Ko/s.
    static func speed(upTo peak: Double) -> UsageScale {
        let peak = max(1024, peak)
        var unit = 1.0
        while peak > unit * 1024 { unit *= 1024 }
        // Close to the next unit, quarters of it are the round figures: `256, 512, 768 Ko/s, 1 Mo/s`.
        let steps = peak / unit > 800 ? [256] : [0.5, 1, 2, 5, 10, 20, 50, 100, 200]
        return UsageScale(upTo: peak / unit, by: steps, unit: unit)
    }

    /// `0, 5, 10 Go`: the top is what the machine may take, round or not.
    static func amount(of limit: Double) -> UsageScale {
        guard limit > 0 else { return UsageScale(marks: [0, 1]) }
        var unit = 1.0
        while limit >= unit * 1024 { unit *= 1024 }
        func isWhole(_ value: Double) -> Bool { value.rounded() == value }
        let total = limit / unit
        let parts = [4, 3, 2].first { isWhole(total / Double($0)) } ?? [3, 2].first { isWhole(2 * total / Double($0)) } ?? 1
        return UsageScale(marks: (0...parts).map { limit * Double($0) / Double(parts) })
    }

    private init(marks: [Double]) {
        self.marks = marks
    }

    /// The first step that goes past the peak in five or less.
    private init(upTo peak: Double, by steps: [Double], unit: Double) {
        let step = steps.first { peak <= $0 * 5 } ?? steps[steps.count - 1]
        marks = (0...Int((peak / step).rounded(.up))).map { Double($0) * step * unit }
    }
}

import Foundation
import ProxmoxKit

/// The measures of one period, ready to be drawn: few enough for a line to be read, and cut where nothing was measured.
nonisolated struct UsageTrace: Sendable {
    struct Point: Identifiable, Hashable, Sendable {
        /// Counted from the latest, so that a line keeps its shape in hand when the period changes.
        let id: Int
        /// Points of one stretch follow each other. The machine was off between two stretches.
        let stretch: Int
        let sample: UsageSample
    }

    let span: HistorySpan
    let interval: DateInterval
    /// Oldest first.
    let points: [Point]
    private let step: TimeInterval

    /// More would be a scribble.
    private static let capacity = 96.0

    /// - Parameters:
    ///   - samples: oldest first.
    ///   - now: where the period ends, unless the last measure is fresh: the line then goes to the edge.
    init(_ samples: [UsageSample], over span: HistorySpan, until now: Date) {
        let finest = zip(samples, samples.dropFirst()).map { $1.date.timeIntervalSince($0.date) }.filter { $0 > 0 }.min() ?? span.usualStep
        let step = finest * max(1, (span.duration / finest / Self.capacity).rounded(.up))
        let averages = samples.averaged(every: step)
        let end = averages.last.map(\.date).flatMap { now.timeIntervalSince($0) <= max(300, step * 2) ? $0 : nil } ?? now
        let interval = DateInterval(start: end.addingTimeInterval(-span.duration), end: end)
        let kept = averages.filter { interval.contains($0.date) }

        var stretch = 0
        points = kept.enumerated().map { index, sample in
            if index > 0, sample.date.timeIntervalSince(kept[index - 1].date) > step * 1.6 { stretch += 1 }
            return Point(id: kept.count - 1 - index, stretch: stretch, sample: sample)
        }
        (self.span, self.interval, self.step) = (span, interval, step)
    }

    /// Whether the last measure is the present.
    var isFresh: Bool { points.last?.sample.date == interval.end }

    /// 0 at the start of the period, 1 at its end.
    func position(of date: Date) -> Double { date.timeIntervalSince(interval.start) / interval.duration }

    /// What was measured at a moment. `nil` when nothing was.
    func point(at date: Date) -> Point? {
        func distance(_ point: Point) -> TimeInterval { abs(point.sample.date.timeIntervalSince(date)) }
        return points.min { distance($0) < distance($1) }.flatMap { distance($0) <= step * 0.8 ? $0 : nil }
    }

    /// Points that no line reaches: measured between two moments off.
    var loners: [Point] {
        Dictionary(grouping: points, by: \.stretch).values.filter { $0.count == 1 }.flatMap(\.self)
    }

    func average(of value: (UsageSample) -> Double) -> Double {
        points.isEmpty ? 0 : points.reduce(0) { $0 + value($1.sample) } / Double(points.count)
    }

    func peak(of value: (UsageSample) -> Double) -> Double {
        points.map { value($0.sample) }.max() ?? 0
    }
}

nonisolated extension [UsageSample] {
    /// One sample for each step of the clock, whatever the moment of the first: a chart read again a minute later keeps its shape.
    fileprivate func averaged(every step: TimeInterval) -> [UsageSample] {
        chunked { Int($0.date.timeIntervalSince1970 / step) == Int($1.date.timeIntervalSince1970 / step) }.map(\.average)
    }

    private func chunked(while belongs: (Element, Element) -> Bool) -> [ArraySlice<Element>] {
        var chunks: [ArraySlice<Element>] = []
        var start = startIndex
        for index in indices where index > start && !belongs(self[index - 1], self[index]) {
            chunks.append(self[start..<index])
            start = index
        }
        if start < endIndex { chunks.append(self[start...]) }
        return chunks
    }
}

nonisolated extension ArraySlice<UsageSample> {
    /// Never of nothing.
    fileprivate var average: UsageSample {
        func mean(_ value: (UsageSample) -> Double) -> Double { reduce(0) { $0 + value($1) } / Double(count) }
        return UsageSample(
            date: Date(timeIntervalSince1970: mean(\.date.timeIntervalSince1970)), processor: mean(\.processor),
            memory: Usage(used: Int64(mean { Double($0.memory.used) }), total: map(\.memory.total).max() ?? 0),
            received: mean(\.received), sent: mean(\.sent), read: mean(\.read), written: mean(\.written)
        )
    }
}

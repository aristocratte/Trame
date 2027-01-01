import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct HistoryTests {
    /// A round minute, an hour and a day of the clock.
    private let start = Date(timeIntervalSince1970: 1_798_329_600)

    /// One sample a minute, whose processor load is its rank.
    private func samples(_ ranks: [Int], every step: Double = 60) -> [UsageSample] {
        ranks.map { rank in
            UsageSample(
                date: start.addingTimeInterval(Double(rank) * step), processor: Double(rank), memory: Usage(used: Int64(rank), total: 100),
                received: Double(rank) * 10, sent: 0, read: 0, written: 0
            )
        }
    }

    private func minute(_ rank: Double) -> Date { start.addingTimeInterval(rank * 60) }

    @Test func `a fresh measure is the edge of the chart`() {
        let trace = UsageTrace(samples(Array(0...90)), over: .hour, until: minute(92))
        #expect(trace.interval == DateInterval(start: minute(30), end: minute(90)))
        #expect(trace.points.map(\.sample.processor) == (30...90).map(Double.init))
        #expect(trace.isFresh)
        #expect(trace.position(of: minute(60)) == 0.5)
    }

    @Test func `a machine that is off leaves the end of the chart empty`() {
        let trace = UsageTrace(samples(Array(0...30)), over: .hour, until: minute(60))
        #expect(trace.interval.end == minute(60))
        #expect(trace.points.count == 31)
        #expect(trace.isFresh == false)
    }

    @Test func `a line is cut where nothing was measured`() {
        let trace = UsageTrace(samples([0, 1, 2, 3, 12, 20, 21]), over: .hour, until: minute(21))
        #expect(trace.points.map(\.stretch) == [0, 0, 0, 0, 1, 2, 2])
        // A line needs two points: this one is drawn as a dot.
        #expect(trace.loners.map(\.sample.processor) == [12])
    }

    @Test func `pointing at a moment gives the nearest measure, or nothing in a hole`() {
        let trace = UsageTrace(samples([0, 1, 2, 3, 12]), over: .hour, until: minute(12))
        #expect(trace.point(at: minute(1.4))?.sample.processor == 1)
        #expect(trace.point(at: minute(1.6))?.sample.processor == 2)
        #expect(trace.point(at: minute(7)) == nil)
    }

    @Test func `too many measures are averaged on the clock, whenever the first one was taken`() {
        // Proxmox VE 9 keeps every minute of a day: a quarter of an hour each is enough to draw.
        let day = samples(Array(0..<1440))
        let trace = UsageTrace(day, over: .day, until: minute(1439))
        #expect(trace.points.count == 96)
        #expect(trace.points[1].sample.processor == 22)
        #expect(trace.points[1].sample.received == 220)
        #expect(trace.isFresh)
        let later = UsageTrace(Array(day.dropFirst(7)), over: .day, until: minute(1439))
        #expect(later.points[1].sample == trace.points[1].sample)
    }

    @Test func `averages and peaks are those of what is drawn`() {
        let trace = UsageTrace(samples([1, 2, 6]), over: .hour, until: minute(6))
        #expect(trace.average(of: \.processor) == 3)
        #expect(trace.peak(of: \.processor) == 6)
    }

    @Test func `no measure, no line`() {
        let trace = UsageTrace([], over: .week, until: start)
        #expect(trace.points.isEmpty)
        #expect(trace.peak(of: \.processor) == 0)
        #expect(trace.average(of: \.processor) == 0)
        #expect(trace.point(at: start) == nil)
        #expect(trace.interval.duration == 604_800)
    }

    @Test func `time marks fall on round moments, away from the edges`() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        // 23:58, on a Saturday.
        let end = start.addingTimeInterval(-120)
        func ticks(_ span: HistorySpan) -> [Date] {
            span.ticks(in: DateInterval(start: end.addingTimeInterval(-span.duration), end: end), calendar: calendar)
        }
        #expect(ticks(.hour).map { calendar.component(.minute, from: $0) } == [10, 20, 30, 40, 50])
        #expect(ticks(.day).map { calendar.component(.hour, from: $0) } == [4, 8, 12, 16, 20])
        #expect(ticks(.week).count == 6)
        #expect(ticks(.month).allSatisfy { calendar.component(.weekday, from: $0) == 2 })
        #expect(ticks(.year).allSatisfy { calendar.component(.day, from: $0) == 1 })
    }

    @Test(arguments: [
        (0.0, [0.0, 1, 2, 3, 4]), (0.035, [0, 1, 2, 3, 4]), (0.053, [0, 2, 4, 6]), (0.47, [0, 10, 20, 30, 40, 50]), (0.97, [0, 20, 40, 60, 80, 100]),
        (1.2, [0, 20, 40, 60, 80, 100]),
    ])
    func `a share stops at a round figure above its peak, and never over the whole`(peak: Double, percents: [Double]) {
        #expect(UsageScale.share(upTo: peak).marks.map { ($0 * 100).rounded() } == percents)
    }

    @Test(arguments: [
        (0.0, ["0 o/s", "256 o/s", "512 o/s", "768 o/s", "1 Ko/s"]), (4030.0, ["0 o/s", "1 Ko/s", "2 Ko/s", "3 Ko/s", "4 Ko/s"]),
        (614_290.0, ["0 o/s", "200 Ko/s", "400 Ko/s", "600 Ko/s"]), (1_031_953.0, ["0 o/s", "256 Ko/s", "512 Ko/s", "768 Ko/s", "1 Mo/s"]),
        (2_300_000.0, ["0 o/s", "512 Ko/s", "1 Mo/s", "1,5 Mo/s", "2 Mo/s", "2,5 Mo/s"]),
    ])
    func `a speed is marked in the figures people read`(peak: Double, marks: [String]) {
        #expect(UsageScale.speed(upTo: peak).marks.map { Metric.network.text($0).replacingOccurrences(of: "\u{00A0}", with: " ") } == marks)
    }

    @Test(arguments: [
        (10.0, [0.0, 5, 10]), (4, [0, 1, 2, 3, 4]), (6, [0, 2, 4, 6]), (1.5, [0, 0.5, 1, 1.5]), (3.7, [0, 3.7]),
    ] as [(Double, [Double])])
    func `an amount goes up to its limit`(limit: Double, marks: [Double]) {
        #expect(UsageScale.amount(of: limit * 1_073_741_824).marks.map { $0 / 1_073_741_824 } == marks)
    }

    @Test func `the memory is drawn under the highest limit of the period`() {
        let raised = [(0.0, 1.0, 4.0), (1, 2, 8)].map { rank, used, total in
            UsageSample(
                date: minute(rank), processor: 0, memory: Usage(used: Int64(used) << 30, total: Int64(total) << 30), received: 0, sent: 0, read: 0, written: 0
            )
        }
        #expect(Metric.memory.scale(for: UsageTrace(raised, over: .hour, until: minute(1))).ceiling == Double(8 << 30))
    }
}

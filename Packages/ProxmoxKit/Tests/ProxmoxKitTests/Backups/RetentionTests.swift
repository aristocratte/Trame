import Foundation
import Testing
@testable import ProxmoxKit

struct RetentionTests {
    /// Monday 4 January 2027, 03:00 UTC.
    private let monday = Date(timeIntervalSince1970: 1_799_031_600)

    private func date(_ days: Double, _ hours: Double = 0) -> Date { monday.addingTimeInterval(days * 86_400 + hours * 3600) }
    private func days(_ dates: [Date]) -> [Double] { dates.map { $0.timeIntervalSince(monday) / 86_400 } }
    private func nights(_ range: ClosedRange<Int>) -> [Date] { range.map { date(Double($0)) } }

    @Test(arguments: [
        ("keep-all=1", "keep-all=1"), ("", "keep-all=1"), ("keep-last=0", "keep-all=1"), ("keep-weekly=4,keep-daily=7", "keep-daily=7,keep-weekly=4"),
        ("keep-last=3,keep-hourly=24,keep-yearly=2,keep-monthly=6", "keep-last=3,keep-hourly=24,keep-monthly=6,keep-yearly=2"),
    ])
    func `is read and written as Proxmox does`(read: String, written: String) {
        #expect(Retention(Fields(read)).text == written)
    }

    @Test func `nothing is deleted without a number`() {
        let course = Retention().course(of: [date(-30)], then: nights(0...9), in: .gmt)
        #expect(course.kept.count == 11)
        #expect(course.deleted.isEmpty)
    }

    @Test func `the last ones, whenever they were made`() {
        let course = Retention([.last: 3]).course(of: [date(-60)], then: nights(0...9), in: .gmt)
        #expect(days(course.kept) == [9, 8, 7])
        // One made by hand counts like the others, and goes when three newer ones are there.
        #expect(course.deleted[date(-60)] == date(2))
    }

    /// Weeks are those of the ISO calendar, and each option only looks at what those before it have left.
    @Test func `days, then weeks, then months`() {
        let course = Retention([.daily: 7, .weekly: 4, .monthly: 2]).course(then: nights(0...99), in: .gmt)
        #expect(days(course.kept.prefix(7).map(\.self)) == [99, 98, 97, 96, 95, 94, 93])
        // Sundays: day 90 is one, since day 6 is.
        #expect(days(Array(course.kept.dropFirst(7).prefix(4))) == [90, 83, 76, 69])
        #expect(course.kept.count == 13)
    }

    @Test func `two in a day share it, and the later one stays`() {
        let course = Retention([.daily: 2]).course(then: [date(0), date(0, 6), date(1), date(1, 6)], in: .gmt)
        #expect(course.kept == [date(1, 6), date(0, 6)])
    }

    @Test func `a job that runs each week keeps as many weeks as it keeps days`() {
        let sundays = (0...20).map { date(Double($0) * 7 + 6) }
        #expect(Retention([.daily: 7]).course(then: sundays, in: .gmt).kept.count == 7)
    }

    @Test func `a protected one is up to whoever protects it`() {
        // Left out by the caller, it neither goes nor takes a place.
        #expect(Retention([.last: 1]).course(then: nights(0...1), in: .gmt).kept == [date(1)])
    }
}

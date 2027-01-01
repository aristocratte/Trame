import Foundation
import Testing
@testable import ProxmoxKit

struct CalendarEventTests {
    /// Seconds since 1 January 1970, which was a Thursday.
    private static func at(_ days: Int, _ hours: Int = 0, _ minutes: Int = 0, _ seconds: Int = 0) -> Int { ((days * 24 + hours) * 60 + minutes) * 60 + seconds }

    /// What the library of Proxmox is tested with: a schedule, a moment, and the next time it comes round.
    private static let answers: [(String, Int, Int)] = [
        ("0", at(0), at(0, 1)), ("*", at(0), at(0, 0, 1)), ("*:0", at(0), at(0, 1)), ("*:*:*", at(0), 1), ("*:3:5", at(0), at(0, 0, 3, 5)),
        ("mon *:*", at(0), at(4)), ("mon 2:50", at(0), at(4, 2, 50)), ("wed", at(0), at(6)), ("thu", at(0), at(7)), ("sun", at(0), at(3)),
        ("4..10/2:0", at(0, 5), at(0, 6)), ("4..10/2:0", at(0, 11), at(1, 4)), ("10,5:8,4", at(0), at(0, 5, 4)), ("6,4..10:23,5/5", at(0), at(0, 4, 5)),
        ("5/2:0", at(0, 5), at(0, 7)), ("1:0", at(0, 15), at(1, 1)), ("daily", 1, at(1)), ("02-28", at(0), at(58)), ("02-29", at(0), at(789)), ("1965/5-01-01", -1, at(0)),
        // 31 July and 31 December 2020.
        ("2020-7..9-2/2", at(18_474), at(18_476)), ("2020,2021-12-31", at(18_474), at(18_627)),
        ("minutely", at(0), at(0, 0, 1)), ("hourly", at(0), at(0, 1)), ("weekly", at(0), at(4)), ("monthly", at(0), at(31)), ("quarterly", at(0), at(90)),
        ("semi-annually", at(0), at(181)), ("yearly", at(0), at(365)),
    ]

    @Test(arguments: answers)
    func `comes round when Proxmox says it does`(text: String, after: Int, next: Int) throws {
        let event = try #require(CalendarEvent("\(text) UTC"))
        // The end of the text decides, not the time of the server.
        let elsewhere = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(event.next(after: Date(timeIntervalSince1970: Double(after)), in: elsewhere) == Date(timeIntervalSince1970: Double(next)))
    }

    @Test(arguments: ["2021-02-29", "02-30"])
    func `some days never come`(text: String) throws {
        #expect(try #require(CalendarEvent(text)).next(after: Date(timeIntervalSince1970: 0), in: .gmt) == nil)
    }

    @Test(arguments: ["mon,wed..fri", "fri..mon", "MON", "monDay", "mon,tue..wednesday,fri..sat 02:30", "*-*-1,15 03:00", "*/6:00", "sat *-1..7 15:00"])
    func `understands what Proxmox does`(text: String) {
        #expect(CalendarEvent(text) != nil)
    }

    @Test(arguments: ["", " 02:30", "02:30 ", "02:60", "lundi 02:30", "mon, tue", "10..5:00", "*/0:30", "2h30", "Daily", "*-*-32"])
    func `and nothing else`(text: String) {
        #expect(CalendarEvent(text) == nil)
    }

    /// `24` is no hour: Proxmox takes it for a minute, and the job for one that runs each hour.
    @Test func `midnight is not 24:00`() {
        #expect(CalendarEvent("24:00") == CalendarEvent("*:24"))
    }

    /// In Paris, 02:30 does not exist on 29 March 2026: Proxmox waits for the next day.
    @Test func `an hour that the change of time leaves out goes by`() throws {
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        let saturday = Date(timeIntervalSince1970: 1_774_661_400)
        #expect(CalendarEvent("02:30")?.next(after: saturday, in: paris) == Date(timeIntervalSince1970: 1_774_830_600))
        #expect(CalendarEvent("03:00")?.next(after: saturday.addingTimeInterval(1800), in: paris) == Date(timeIntervalSince1970: 1_774_746_000))
    }

    @Test func `all the times between two dates, up to a limit`() throws {
        let event = try #require(CalendarEvent("mon..fri 12:00"))
        let start = Date(timeIntervalSince1970: 0)
        #expect(event.dates(from: start, to: start.addingTimeInterval(14 * 86_400), in: .gmt, limit: 100).count == 10)
        #expect(event.dates(from: start, to: start.addingTimeInterval(14 * 86_400), in: .gmt, limit: 3).count == 3)
    }
}

struct RhythmTests {
    private let time = Rhythm.Time(hour: 2, minute: 30)!

    @Test(arguments: [
        ("02:30", "02:30"), ("2:30", "02:30"), ("daily", "00:00"), ("mon..sun 02:30", "02:30"), ("mon,tue,wed,thu,fri 2:30", "mon..fri 02:30"), ("sat,sun 21:00", "sat,sun 21:00"),
        ("sun,mon..wed 02:30", "mon..wed,sun 02:30"), ("*-*-1 03:00", "*-*-1 03:00"), ("monthly", "*-*-1 00:00"), ("*-*-15,1,2,3 03:00", "*-*-1..3,15 03:00"),
    ])
    func `is written as Proxmox does`(read: String, written: String) throws {
        #expect(try #require(Rhythm(read)).schedule == written)
    }

    @Test(arguments: ["*/6:00", "02:30,45", "sat *-*-1..7 15:00", "2027-*-* 03:00", "*-12-24 03:00", "02:30:15", "02:30 UTC", "tous les jours"])
    func `the rest has none`(text: String) {
        #expect(Rhythm(text) == nil)
    }

    @Test func `keeps one day at least`() {
        var rhythm = Rhythm.everyDay(at: time)
        for day in Weekday.allCases { rhythm.toggle(day) }
        #expect(rhythm.days == .week([.sunday]))
        rhythm = .firstOfTheMonth(at: time)
        rhythm.toggle(dayOfTheMonth: 1)
        rhythm.toggle(dayOfTheMonth: 32)
        #expect(rhythm.days == .month([1]))
    }

    @Test func `the clock goes round`() {
        #expect(Rhythm.Time(hour: 23, minute: 45)?.adding(minutes: 30).text == "00:15")
        #expect(Rhythm.Time(hour: 0, minute: 0)?.adding(minutes: -30).text == "23:30")
        #expect(Rhythm.Time(hour: 24, minute: 0) == nil)
    }
}

import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct BackupWordsTests {
    @Test(arguments: [
        ("02:30", "Chaque jour à 02:30"), ("mon..fri 02:30", "Du lundi au vendredi à 02:30"), ("sat,sun 12:00", "Le week-end à 12:00"),
        ("mon,thu 02:30", "Chaque lundi, jeudi à 02:30"), ("*-*-1 03:00", "Le 1er du mois à 03:00"), ("*-*-1,15 03:00", "Les 1er, 15 du mois à 03:00"), ("*/4:00", "*/4:00"),
    ])
    func `a schedule is said as people say it, or as it is written`(schedule: String, words: String) {
        #expect(BackupJob(machines: .all(except: []), destination: .storage("local"), schedule: schedule).rhythm == words)
    }

    @Test func `what is kept is said, and what that comes to after a year`() throws {
        #expect(Retention([.daily: 7, .weekly: 4, .monthly: 1]).words == "7\u{00A0}jours, 4\u{00A0}semaines, 1\u{00A0}mois")
        #expect(Retention().words == "Toutes gardées")
        let outlook = try #require(Retention([.last: 3]).outlook(of: "02:30", from: Date(timeIntervalSince1970: 1_798_650_000)))
        #expect(outlook.count == 3)
    }

    @Test func `machines are named, those left out too`() {
        let machines = [Machine.sample(id: 100, name: "web"), .sample(id: 110, name: "home-lab")]
        func words(_ selection: BackupJob.Selection) -> String { BackupJob(machines: selection, destination: .storage("local"), schedule: "02:30").subjects(among: machines) }
        #expect(words(.all(except: [])) == "Toutes les machines")
        #expect(words(.all(except: [110])) == "Toutes sauf home-lab")
        // One that is gone still has its number.
        #expect(words(.only([100, 120])) == "web, 120")
    }

    @Test(arguments: [("2:30", "02:30"), ("02h30", "02:30"), ("0230", "02:30"), ("7", "07:00"), ("25:00", nil), ("midi", nil)] as [(String, String?)])
    func `a time is read however it is typed`(typed: String, time: String?) { #expect(TimeEntry.read(typed)?.text == time) }
}

struct BackupWeightTests {
    @Test func `what is proposed has a chance to fit`() {
        #expect(BackupWeight(each: 1 << 30, free: 100 << 30).proposal == Retention([.daily: 7, .weekly: 4, .monthly: 6]))
        #expect(BackupWeight(each: 10 << 30, free: 40 << 30).proposal == Retention([.last: 3]))
        // Nothing fits: one at least, and the sheet says that there is no room.
        let tight = BackupWeight(each: 50 << 30, free: 40 << 30)
        #expect(tight.proposal == Retention([.last: 1]))
        #expect(!tight.fits(keeping: 1))
    }

    @Test func `a machine weighs what its last backup did, a container half of what it holds`() {
        let load = Machine.Load(processor: 0, memory: 1, memoryOnHost: 1, disk: 8 << 30, uptime: .seconds(1), received: 0, sent: 0)
        let machines = [Machine.sample(id: 100, load: load), .sample(id: 109, load: load)]
        #expect(BackupWeight(of: machines, latest: [109: Volume(id: "b", kind: .backup, size: 16 << 30, createdAt: .now, machine: 109, notes: nil, isProtected: false)], on: nil).each == 20 << 30)
    }
}

struct BackupJobsFlowTests {
    @Test func `once every machine is taken each night, none is left without a backup job`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
        await session.refresh()
        let desk = BackupJobsDesk(session)
        await desk.load()
        #expect(desk.content.value?.jobs.isEmpty == true)
        #expect(desk.content.value?.latest[109] != nil)
        try await session.link.parts.backupJobs.add(BackupJob(machines: .all(except: [110]), destination: .storage("local"), schedule: "02:30"))
        #expect(try await session.link.parts.overview.machinesWithoutBackupJob() == [110])
        await desk.load()
        #expect(desk.content.value?.jobs.first?.nextRun != nil)
        await #expect(throws: ProxmoxError.self) { try await session.link.parts.backupJobs.add(BackupJob(machines: .all(except: []), destination: .storage("local"), schedule: "un jour")) }
    }

    @Test func `what is kept is said as one speaks`() {
        #expect(Retention([.last: 1]).words == "la dernière")
        #expect(Retention([.last: 3, .weekly: 1]).words == "3\u{00A0}dernières, 1\u{00A0}semaine")
    }
}

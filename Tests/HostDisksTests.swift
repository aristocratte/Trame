import ProxmoxKit
import Testing
@testable import Trame

struct HostDisksTests {
    private func disk(_ use: String?, partitions: [HostDisk.Partition] = []) -> HostDisk {
        HostDisk(path: "/dev/sda", model: "", kind: .ssd, size: 1 << 40, health: .good, life: nil, use: use, hasPartitionTable: false, partitions: partitions)
    }

    @Test func `a disk the server lives on cannot be wiped, one with old files can`() {
        #expect(disk(nil, partitions: [.init(path: "/dev/sda3", size: 1, use: "LVM", isMounted: false)]).isInUse)
        #expect(disk("ZFS").isInUse)
        #expect(disk(nil, partitions: [.init(path: "/dev/sda1", size: 1, use: "ext4", isMounted: true)]).isInUse)
        #expect(!disk(nil, partitions: [.init(path: "/dev/sda1", size: 1, use: "ntfs", isMounted: false)]).isInUse)
        #expect(disk(nil, partitions: [.init(path: "/dev/sda1", size: 1, use: "ntfs", isMounted: false)]).contents == "ntfs")
    }

    @Test func `what matters comes first, and what fails before that`() {
        let report = DiskReport(health: .good, attributes: [
            .init(id: 1, name: "Raw_Read_Error_Rate", value: 100, threshold: 6, raw: "0"), .init(id: 9, name: "Power_On_Hours", value: 95, threshold: 0, raw: "21034"),
            .init(id: 184, name: "End-to-End_Error", value: 10, threshold: 99, raw: "3"),
        ])
        #expect(report.lines.map(\.title) == ["En marche", "End-to-End Error", "Raw Read Error Rate"])
        #expect(report.lines.map(\.isFailing) == [false, true, false])
    }

    @Test(arguments: [
        ("Power On Hours", "14,384", "En marche", "14\u{202F}384\u{00A0}h"), ("Power_On_Hours", "21336h+08m+03.500s", "En marche", "21\u{202F}336\u{00A0}h"),
        ("Data Units Written", "14,930,911 [7.64 TB]", "Écrit en tout", "7\u{00A0}To"), ("Temperature", "26 Celsius", "Température", "26\u{00A0}°C"),
        ("Temperature_Celsius", "31 (Min/Max 20/45)", "Température", "31\u{00A0}°C"), ("Temperature Sensor 2", "41 Celsius", "Capteur 2", "41\u{00A0}°C"),
        ("Percentage Used", "1%", "Usure", "1\u{00A0}%"), ("Critical Warning", "0x00", "Alerte", "Aucune"), ("Critical Warning", "0x04", "Alerte", "0x04"),
        ("Warning  Comp. Temperature Time", "0", "Temps passé trop chaud", "0\u{00A0}min"), ("Vendor_Thing", "12 of 40", "Vendor Thing", "12 of 40"),
    ]) func `what a disk says is told in French`(name: String, raw: String, title: String, value: String) throws {
        let line = try #require(DiskReport(health: .good, attributes: [.init(id: 1, name: name, value: 100, threshold: 0, raw: raw)]).lines.first)
        #expect(line.title == title)
        #expect(line.value == value)
    }

    @Test func `a pool is made of a free disk, and gives it back`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
        let link = session.link.parts.disks
        var plan = DiskPlan()
        (plan.name, plan.disks) = ("tank", ["/dev/sda"])
        try await session.end(of: link.make(plan, on: "aris"))
        let pool = try #require(try await link.diskPools(of: "aris").first { $0.name == "tank" })
        #expect(try await link.physicalDisks(of: "aris").first { $0.path == "/dev/sda" }?.isFree == false)
        await #expect(throws: ProxmoxError.self) { _ = try await link.make(plan, on: "aris") }
        try await session.end(of: link.destroy(pool, on: "aris"))
        #expect(try await link.physicalDisks(of: "aris").first { $0.path == "/dev/sda" }?.isFree == true)
        // The one the server is installed on.
        await #expect(throws: ProxmoxError.self) { _ = try await link.wipe("/dev/nvme0n1", on: "aris") }
    }
}

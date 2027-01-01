import Testing
@testable import ProxmoxKit

struct HostDiskTests {
    private static let task = #""UPID:pve:0000ABCD:00000001:6B308956:zfscreate:tank:root@pam:""#

    @Test func `partitions are found under their disk`() async throws {
        let list = #"[{"devpath":"/dev/nvme0n1","gpt":1,"health":"PASSED","model":"SSSTC","rpm":0,"size":256060514304,"type":"nvme","used":"partitions","wearout":99},{"devpath":"/dev/nvme0n1p3","gpt":1,"parent":"/dev/nvme0n1","size":254985707008,"type":"partition","used":"LVM"},{"devpath":"/dev/sda","gpt":0,"health":"UNKNOWN","model":"QEMU","size":1000,"type":"hdd","wearout":"N/A"}]"#
        let disks = try await StubServer("GET /nodes/pve/disks/list", .data(list)).client.physicalDisks(of: "pve")
        #expect(disks.map(\.path) == ["/dev/nvme0n1", "/dev/sda"])
        #expect(disks[0].partitions.map(\.use) == ["LVM"] && disks[0].use == nil && !disks[0].isFree)
        #expect(disks[0].health == .good && disks[0].life == 0.99)
        #expect(disks[1].isFree && disks[1].health == .unknown && disks[1].life == nil)
    }

    @Test func `an NVMe disk speaks in lines, a SATA one in attributes`() async throws {
        let server = try StubServer("GET /nodes/pve/disks/smart", .data(#"{"health":"PASSED","type":"text","text":"\nSMART/Health Information (NVMe Log 0x02)\nTemperature:                        35 Celsius\nPower On Hours:                     12,345\n"}"#))
        #expect(try await server.client.report(on: "/dev/nvme0n1", of: "pve").facts == [.init(name: "Temperature", value: "35 Celsius"), .init(name: "Power On Hours", value: "12,345")])
        let sata = try StubServer("GET /nodes/pve/disks/smart", .data(#"{"health":"FAILED!","type":"ata","attributes":[{"id":"  5","name":"Reallocated_Sector_Ct","value":10,"worst":10,"threshold":36,"raw":"1204"}]}"#))
        let report = try await sata.client.report(on: "/dev/sda", of: "pve")
        #expect(report.health == .failing && report.attributes.first?.isFailing == true)
    }

    @Test func `each kind of pool is read, even without ZFS`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/disks/lvm": [.data(#"{"leaf":0,"children":[{"name":"pve","size":100,"free":10,"leaf":0,"children":[{"name":"/dev/sda3","leaf":1}]}]}"#)],
            "GET /nodes/pve/disks/lvmthin": [.data(#"[{"lv":"data","vg":"pve","lv_size":80,"used":20}]"#)],
            "GET /nodes/pve/disks/zfs": [.refusal(status: 500, message: "zfsutils-linux not installed")], "GET /nodes/pve/disks/directory": [.data("[]")],
        ])
        #expect(try await server.client.diskPools(of: "pve") == [
            DiskPool(name: "pve", kind: .lvm, usage: Usage(used: 90, total: 100), members: ["/dev/sda3"]), DiskPool(name: "data", kind: .thin(group: "pve"), usage: Usage(used: 20, total: 80)),
        ])
    }

    @Test func `a plan only says what its kind needs`() async throws {
        let server = try StubServer(["POST /nodes/pve/disks/zfs": [.data(Self.task)], "POST /nodes/pve/disks/directory": [.data(Self.task)]])
        var plan = DiskPlan()
        (plan.name, plan.disks, plan.redundancy) = ("tank", ["/dev/sda", "/dev/sdb"], .mirror)
        _ = try await server.client.make(plan, on: "pve")
        (plan.shape, plan.disks, plan.addsStorage) = (.directory, ["/dev/sda"], false)
        _ = try await server.client.make(plan, on: "pve")
        #expect(server.requests.map(\.body) == [
            "name=tank&add_storage=1&devices=%2Fdev%2Fsda%2C%2Fdev%2Fsdb&raidlevel=mirror&compression=on&ashift=12", "name=tank&add_storage=0&device=%2Fdev%2Fsda&filesystem=ext4",
        ])
    }

    @Test func `a pool that is destroyed takes its storage along`() async throws {
        let server = try StubServer(["DELETE /nodes/pve/disks/lvmthin/data": [.data(Self.task)], "DELETE /nodes/pve/disks/directory/films": [.data(Self.task)]])
        _ = try await server.client.destroy(DiskPool(name: "data", kind: .thin(group: "pve"), usage: nil), on: "pve")
        _ = try await server.client.destroy(DiskPool(name: "/mnt/pve/films", kind: .folder, usage: nil), on: "pve")
        #expect(server.requests.map(\.query) == ["cleanup-config=1&cleanup-disks=1&volume-group=pve", "cleanup-config=1&cleanup-disks=1"])
    }
}

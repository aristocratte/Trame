import Foundation
import Testing
@testable import ProxmoxKit

struct GuestReportTests {
    private static let agent = "GET /nodes/pve/qemu/110/agent"

    @Test func `the agent says what runs inside, how full it is and who is there`() async throws {
        let server = try StubServer([
            "\(Self.agent)/get-osinfo": [.data(#"{"result":{"id":"debian","name":"Debian GNU/Linux","pretty-name":"Debian GNU/Linux 13 (trixie)","kernel-release":"6.12.57+deb13-cloud-amd64"}}"#)],
            // Bind mounts, the image of a snap, a disc, and a file system nobody has measured.
            "\(Self.agent)/get-fsinfo": [.data(#"""
            {"result":[
              {"name":"sda15","mountpoint":"/boot/efi","type":"vfat","used-bytes":9000000,"total-bytes":130000000,"disk":[]},
              {"name":"sda1","mountpoint":"/var/lib/docker/volumes","type":"ext4","used-bytes":36000000000,"total-bytes":84000000000,"disk":[]},
              {"name":"sda1","mountpoint":"/","type":"ext4","used-bytes":36000000000,"total-bytes":84000000000,"disk":[]},
              {"name":"loop0","mountpoint":"/snap/core22/1","type":"squashfs","used-bytes":70000000,"total-bytes":70000000,"disk":[]},
              {"name":"sr0","mountpoint":"/media/cdrom","type":"iso9660","used-bytes":600000000,"total-bytes":600000000,"disk":[]},
              {"name":"sdb1","mountpoint":"/srv","type":"xfs","disk":[]}]}
            """#)],
            "\(Self.agent)/get-users": [.data(#"{"result":[{"user":"debian","login-time":1798400000.5},{"user":"root","login-time":1798300000}]}"#)],
        ])
        let report = try #require(try await server.client.guestReport(of: .sample(.virtualMachine, id: 110)))
        #expect(report.system == "Debian GNU/Linux 13 (trixie)")
        #expect(report.kernel == "6.12.57+deb13-cloud-amd64")
        #expect(report.fileSystems.map(\.path) == ["/", "/boot/efi"])
        #expect(report.fileSystems.first?.usage == Usage(used: 36_000_000_000, total: 84_000_000_000))
        #expect(report.sessions.map(\.user) == ["root", "debian"])
    }

    /// Red Hat keeps some commands from its agent.
    @Test func `what the agent does not answer is left out, not the rest`() async throws {
        let unknown = StubServer.Reply.data(#"{"result":{"error":{"class":"CommandNotFound","desc":"Command guest-get-users has been disabled"}}}"#)
        let server = try StubServer([
            "\(Self.agent)/get-osinfo": [.data(#"{"result":{"name":"Microsoft Windows","pretty-name":"Windows 11 Pro","kernel-release":"26100"}}"#)],
            "\(Self.agent)/get-fsinfo": [unknown], "\(Self.agent)/get-users": [unknown],
        ])
        let report = try #require(try await server.client.guestReport(of: .sample(.virtualMachine, id: 110)))
        #expect(report.system == "Windows 11 Pro")
        #expect(report.fileSystems.isEmpty && report.sessions.isEmpty)
    }

    @Test func `without an agent, one question is enough`() async throws {
        let server = try StubServer("\(Self.agent)/get-osinfo", .refusal(status: 500, message: "QEMU guest agent is not running"))
        #expect(try await server.client.guestReport(of: .sample(.virtualMachine, id: 110)) == nil)
        #expect(server.requests.count == 1)
        #expect(try await server.client.guestReport(of: .sample(.virtualMachine, id: 110, isRunning: false)) == nil)
        #expect(server.requests.count == 1)
    }

    @Test func `a container tells how much of its swap is taken`() async throws {
        let server = try StubServer("GET /nodes/pve/lxc/109/status/current", .data(#"{"swap":196755456,"maxswap":536870912,"status":"running"}"#))
        #expect(try await server.client.guestReport(of: .sample(.container))?.swap == Usage(used: 196_755_456, total: 536_870_912))
    }

    @Test func `the monitor answers in plain lines`() async throws {
        let server = try StubServer("POST /nodes/pve/qemu/110/monitor", .data(#""VM status: running\r\n""#))
        #expect(try await server.client.monitor("info status", of: .sample(.virtualMachine, id: 110)) == "VM status: running")
        #expect(server.requests.last?.body == "command=info%20status")
    }
}

struct MigrationOutlookTests {
    @Test func `what keeps a virtual machine where it is`() async throws {
        let server = try StubServer("GET /nodes/pve/qemu/110/migrate", .data(#"""
        {"running":1,"allowed_nodes":["pve3"],"not_allowed_nodes":{"pve2":{"unavailable_storages":["nvme"],"unavailable-resources":["gpu"]},"pve3":{}},
         "local_disks":[{"volid":"local:iso/debian.iso","size":1,"cdrom":1},{"volid":"local-lvm:vm-110-cloudinit","cdrom":1},{"volid":"local-lvm:vm-110-disk-0","size":34359738368,"cdrom":0}],
         "local_resources":["hostpci0","usb0"],"mapped-resource-info":{"hostpci0":{"name":"gpu","live-migration":1}},"mapped-resources":["hostpci0"]}
        """#))
        let outlook = try #require(try await server.client.outlook(of: .sample(.virtualMachine, id: 110)))
        #expect(outlook.missing == ["pve2": ["nvme", "gpu"]])
        #expect(outlook.devices == ["usb0"])
        #expect(outlook.disc == "local:iso/debian.iso")
    }

    @Test func `nobody is asked about a container`() async throws {
        let server = try StubServer([:])
        #expect(try await server.client.outlook(of: .sample(.container)) == nil)
        #expect(server.requests.isEmpty)
    }
}

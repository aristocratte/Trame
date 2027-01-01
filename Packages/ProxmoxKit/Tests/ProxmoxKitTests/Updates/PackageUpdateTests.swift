import Foundation
import Testing
@testable import ProxmoxKit

struct PackageUpdateTests {
    @Test func `versions are in the order of dpkg`() {
        let older = ["1.0~rc1", "1.0", "1.0-1", "1.0-1+b1", "1.0-1+deb12u2", "1.0-1+deb12u10", "1.0.1", "1.0.10", "1:0.9"]
        #expect(older.shuffled().map(DebianVersion.init).sorted().map(\.text) == older)
        #expect(DebianVersion("6.8.12-4") < DebianVersion("6.8.12-43"))
        #expect(!(DebianVersion("1.010") < DebianVersion("1.10")) && !(DebianVersion("1.10") < DebianVersion("1.010")))
    }

    @Test func `packages of one source are one family, named after the best known`() async throws {
        let list = #"[{"Package":"libsystemd0","OldVersion":"252.31","Version":"252.39","Origin":"Debian","Title":"systemd utility library"},{"Package":"systemd","OldVersion":"252.31","Version":"252.39","Origin":"Debian"},{"Package":"udev","OldVersion":"252.31","Version":"252.39","Origin":"Debian"},{"Package":"proxmox-kernel-6.8.12-43-pve-signed","Version":"6.8.12-43","Origin":"Proxmox"},{"Package":"proxmox-kernel-6.8","OldVersion":"6.8.12-4","Version":"6.8.12-43","Origin":"Proxmox"},{"Package":"proxmox-kernel-helper","OldVersion":"8.1.0","Version":"8.1.4","Origin":"Proxmox"}]"#
        let families = UpdateFamily.families(of: try await StubServer("GET /nodes/pve/apt/update", .data(list)).client.updates(of: "pve"))
        #expect(families.map(\.id) == ["proxmox-kernel-6.8", "proxmox-kernel-helper", "systemd"])
        #expect(families.map(\.isKernel) == [true, false, false])
        #expect(families.map(\.packages.count) == [2, 1, 3])
    }

    private static func family(_ packages: (name: String, installed: String?)..., to available: String) -> UpdateFamily {
        UpdateFamily.families(of: packages.map { PackageUpdate(name: $0.name, origin: "x", installed: $0.installed.map(DebianVersion.init), available: DebianVersion(available)) })[0]
    }

    private static let changelog = """
        openssl (3.0.22-1~deb12u2) bookworm-security; urgency=medium

          * Fix out of bounds read
            in the parser (CVE-2026-1234).
            - and in its tests (CVE-2026-1234, CVE-2026-1235)

         -- Somebody <somebody@debian.org>  Mon, 24 Aug 2026 11:08:11 +0200

        openssl (3.0.20-1~deb12u2) bookworm-security; urgency=medium

          * An older flaw (CVE-2025-1)

         -- Somebody <somebody@debian.org>  Tue, 04 Feb 2025 11:08:11 +0200
        """

    @Test func `a changelog stops at the version that is installed`() async throws {
        let answer = String(decoding: try JSONEncoder().encode(Self.changelog), as: UTF8.self)
        let server = try StubServer("GET /nodes/pve/apt/changelog", .data(answer))
        let read = try await server.client.changelog(of: Self.family(("libssl3", "3.0.20-1~deb12u2"), to: "3.0.22-1~deb12u2"), on: "pve")
        #expect(read.entries.map(\.version.text) == ["3.0.22-1~deb12u2"])
        #expect(read.entries[0].changes == [.init("Fix out of bounds read in the parser (CVE-2026-1234)."), .init(depth: 1, "and in its tests (CVE-2026-1234, CVE-2026-1235)")])
        #expect(read.entries[0].date == Date(timeIntervalSince1970: 1_787_569_691))
        #expect(read.flaws == ["CVE-2026-1234", "CVE-2026-1235"])
        #expect(server.requests[0].query == "name=libssl3&version=3.0.22-1~deb12u2")
    }

    @Test func `a package that is not numbered like its source only shows the last entry`() {
        let entries = Changelog.entries(in: Self.changelog)
        #expect(Changelog.news(in: entries, for: Self.family(("libldb2", "2:2.6.2"), to: "2:2.6.3")).count == 1)
        // Built again from the same source: nothing is new.
        #expect(Changelog.news(in: entries, for: Self.family(("openssl", "3.0.22-1~deb12u2"), to: "3.0.22-1~deb12u2+b1")).isEmpty)
    }

    @Test func `a changelog that cannot be had says why`() async throws {
        let server = try StubServer("GET /nodes/pve/apt/changelog", .data(#""E: Failed to fetch https://debian.org  404 Not Found\nRC: 100""#))
        await #expect(throws: ProxmoxError.rejected("E: Failed to fetch https://debian.org  404 Not Found")) { _ = try await server.client.changelog(of: Self.family(("x", nil), to: "1"), on: "pve") }
    }

    @Test func `a signed kernel is told by the one it was made from`() async throws {
        let kernel = "proxmox-kernel-6.8 (6.8.12-43) bookworm; urgency=medium\\n\\n  * new\\n\\n -- P <p@x>  Mon, 24 Aug 2026 11:08:11 +0200\\n\\nproxmox-kernel-6.8 (6.8.12-4) bookworm; urgency=medium\\n\\n  * old\\n"
        let family = Self.family(("proxmox-kernel-6.8", "6.8.12-4"), ("proxmox-kernel-6.8.12-43-pve-signed", nil), to: "6.8.12-43")
        let server = try StubServer(["GET /nodes/pve/apt/changelog": [.data(#""E: Unable to locate package\nRC: 100""#), .data("\"\(kernel)\"")]])
        #expect(try await server.client.changelog(of: family, on: "pve").entries.map(\.changes) == [[.init("new")]])
        #expect(server.requests.map(\.query) == ["name=proxmox-kernel-6.8.12-43-pve&version=6.8.12-43", "name=proxmox-kernel-6.8&version=6.8.12-43"])
    }

    @Test func `a search that failed is no news`() async throws {
        func record(_ start: Int, _ status: String) -> String { #"{"upid":"UPID:pve:0000ABCD:00000001:6B308956:aptupdate::root@pam:","type":"aptupdate","user":"root@pam","starttime":\#(start),"endtime":\#(start + 4),"status":"\#(status)"}"# }
        let server = try StubServer("GET /nodes/pve/tasks", .data("[\(record(300, "command 'apt-get update' failed: exit code 100")),\(record(200, "OK")),\(record(100, "OK"))]"))
        #expect(try await server.client.lastUpdateSearch(for: "pve") == Date(timeIntervalSince1970: 204))
        #expect(server.requests[0].query == "typefilter=aptupdate&limit=20")
    }

    @Test func `a newer kernel that is installed waits for a restart`() async throws {
        let list = #"[{"Package":"proxmox-ve","OldVersion":"8.4.0","Version":"8.4.0","CurrentState":"Installed","RunningKernel":"6.8.12-4-pve"},{"Package":"pve-manager","OldVersion":"8.4.21","Version":"8.4.22","CurrentState":"Installed","ManagerVersion":"8.4.21/2606ac850d46da29"},{"Package":"proxmox-kernel-6.8.12-43-pve-signed","OldVersion":"6.8.12-43","Version":"6.8.12-43","CurrentState":"Installed"},{"Package":"proxmox-kernel-6.8.12-4-pve-signed","OldVersion":"6.8.12-4","Version":"6.8.12-4","CurrentState":"Installed"},{"Package":"criu","Version":"3.17","CurrentState":"ConfigFiles"}]"#
        let software = try await StubServer("GET /nodes/pve/apt/versions", .data(list)).client.software(of: "pve")
        #expect(software.waitingKernel == "6.8.12-43-pve" && software.runningKernel == "6.8.12-4-pve")
        #expect(software.report.split(separator: "\n")[...1] == ["proxmox-ve: 8.4.0 (running kernel: 6.8.12-4-pve)", "pve-manager: 8.4.21 (running version: 8.4.21/2606ac850d46da29)"])
        #expect(software.report.hasSuffix("criu: not correctly installed"))
        #expect(HostSoftware(components: Array(software.components.suffix(2)), runningKernel: "6.8.12-4-pve").waitingKernel == nil)
    }
}

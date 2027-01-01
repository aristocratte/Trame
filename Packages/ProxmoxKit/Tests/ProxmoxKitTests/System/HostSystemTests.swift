import Foundation
import Testing
@testable import ProxmoxKit

struct HostSystemTests {
    private static let task = #""UPID:pve:0000ABCD:00000001:6B308956:srvreload:pveproxy:root@pam:""#

    @Test func `services that are not installed are left out`() async throws {
        let list = #"[{"service":"pveproxy","name":"pveproxy","desc":"PVE API Proxy Server","state":"running","active-state":"active","unit-state":"enabled"},{"service":"corosync","desc":"Corosync Cluster Engine","state":"dead","active-state":"inactive","unit-state":"enabled"},{"service":"syslog","desc":"syslog.service","state":"dead","active-state":"inactive","unit-state":"not-found"},{"service":"postfix","desc":"Postfix","state":"failed","active-state":"failed","unit-state":"disabled"},{"service":"systemd-journald","desc":"Journal Service","state":"running","active-state":"active","unit-state":"static"}]"#
        let server = try StubServer(["GET /nodes/pve/services": [.data(list)], "POST /nodes/pve/services/pveproxy/reload": [.data(Self.task)]])
        let services = try await server.client.services(of: "pve")
        #expect(services.map(\.id) == ["pveproxy", "corosync", "postfix", "systemd-journald"])
        #expect(services.map(\.state) == [.running, .stopped, .failed, .running])
        #expect(services.map(\.startsWithHost) == [true, true, false, nil])
        #expect(services.map(\.isEssential) == [true, false, false, false])
        _ = try await server.client.give(.reload, to: "pveproxy", on: "pve")
    }

    @Test func `the journal goes on where it was left`() async throws {
        let page = #"["s=4f2e;i=1a;b=9c;m=1;t=2;x=3","Dec 27 16:41:02 pve pvedaemon[1234]: <root@pam> starting task UPID:pve:1","-- Reboot --","Jan  3 06:25:01 pve CRON[7]: (root) CMD (true)","s=4f2e;i=1b;b=9c;m=1;t=2;x=3"]"#
        let server = try StubServer(["GET /nodes/pve/journal": [.data(page), .data(#"["s=4f2e;i=1b;b=9c;m=1;t=2;x=3"]"#)]])
        let first = try await server.client.journal(of: "pve", JournalQuery())
        #expect(first.lines == [
            JournalLine(day: "Dec 27", time: "16:41:02", program: "pvedaemon", message: "<root@pam> starting task UPID:pve:1"), JournalLine(day: "", time: "", program: "", message: "-- Reboot --"),
            JournalLine(day: "Jan  3", time: "06:25:01", program: "CRON", message: "(root) CMD (true)"),
        ])
        #expect(first.lines[1].isRestart && !first.lines[0].isRestart)
        let second = try await server.client.journal(of: "pve", JournalQuery(), after: first.end)
        #expect(second.lines.isEmpty && second.end == first.end)
        #expect(server.requests.map(\.query) == ["lastentries=500", "startcursor=s%3D4f2e%3Bi%3D1b%3Bb%3D9c%3Bm%3D1%3Bt%3D2%3Bx%3D3"])
    }

    @Test func `the journal of a service is asked for on the clock of the host`() async throws {
        let server = try StubServer(["GET /nodes/pve/syslog": [.data(#"[{"n":1,"t":"Dec 27 16:41:02 pve sshd[1]: hello"}]"#), .data(#"[{"n":1,"t":"no content"}]"#)]])
        let query = JournalQuery(service: "sshd", since: Date(timeIntervalSince1970: 1_798_300_000), zone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        let page = try await server.client.journal(of: "pve", query)
        #expect(page.lines.map(\.message) == ["hello"] && page.end == .count(1))
        #expect(try await server.client.journal(of: "pve", query, after: page.end).lines.isEmpty)
        #expect(server.requests.map(\.query) == ["service=sshd&start=0&limit=50000&since=2026-12-27%2000%3A46%3A40", "service=sshd&start=1&limit=50000&since=2026-12-27%2000%3A46%3A40"])
    }

    @Test func `a hosts file is checked as Proxmox does`() {
        let text = "# ours\n127.0.0.1 localhost\n192.168.1.125 pve.lan pve\n\n300.1.1.1 a\nfe80::1 b_c # no\n10.0.0.1\n"
        #expect(HostsFile.faults(in: text) == [
            .init(line: 5, reason: .notAnAddress("300.1.1.1")), .init(line: 6, reason: .notAName("b_c")), .init(line: 6, reason: .notAName("#")), .init(line: 7, reason: .nameless),
        ])
        #expect(HostsFile.address(of: "pve", in: text) == "192.168.1.125" && HostsFile.address(of: "nas", in: text) == nil)
    }

    @Test func `a name server that is taken away is not sent`() async throws {
        let server = try StubServer(["GET /nodes/pve/dns": [.data(#"{"dns1":"1.1.1.1","dns2":"100.100.100.100","search":"lan"}"#)], "PUT /nodes/pve/dns": [.data("null")]])
        var servers = try await server.client.nameServers(of: "pve")
        #expect(servers.belongToTailscale)
        servers.addresses.removeLast()
        try await server.client.set(servers, of: "pve")
        #expect(server.requests[1].body == "search=lan&dns1=1.1.1.1")
    }

    @Test func `the shop's answer is read, and a key recognised`() async throws {
        let none = try await StubServer("GET /nodes/pve/subscription", .data(#"{"status":"notfound","message":"There is no subscription key","serverid":"A"}"#)).client.subscription(of: "pve")
        #expect(none.state == .none && none.key == nil)
        let active = try await StubServer("GET /nodes/pve/subscription", .data(#"{"status":"active","key":"pve1c-0123456789","productname":"Community","nextduedate":"2027-03-01"}"#)).client.subscription(of: "pve")
        #expect(active.state == .active && active.ends == Date(timeIntervalSince1970: 1_803_859_200))
        #expect(HostSubscription.isKey("pve1c-0123456789") && !HostSubscription.isKey("pve3c-0123456789"))
    }

    @Test func `what is as usual is taken out of the file`() async throws {
        let server = try StubServer(["GET /nodes/pve/config": [.data(#"{"digest":"d1","startall-onboot-delay":30,"wakeonlan":"mac=BC:24:11:00:00:01,bind-interface=vmbr0"}"#)], "PUT /nodes/pve/config": [.data("null")]])
        var startup = try await server.client.startup(of: "pve")
        #expect(startup == HostStartup(delay: .seconds(30), wakeAddress: "BC:24:11:00:00:01", wakeInterface: "vmbr0", digest: "d1"))
        startup.delay = .zero
        startup.memoryTarget = 90
        try await server.client.set(startup, of: "pve")
        #expect(server.requests[1].body == "wakeonlan=mac%3DBC%3A24%3A11%3A00%3A00%3A01%2Cbind-interface%3Dvmbr0&ballooning-target=90&delete=startall-onboot-delay&digest=d1")
    }
}

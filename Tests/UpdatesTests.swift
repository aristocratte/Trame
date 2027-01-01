import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct UpdatesTests {
    private func session() -> ServerSession { ServerSession(name: "aris", link: RecordedLink(pace: 0)) }

    private func family(_ names: [String], from installed: String?, to available: String, origin: String = "Debian") -> UpdateFamily {
        UpdateFamily.families(of: names.map { PackageUpdate(name: $0, origin: origin, installed: installed.map(DebianVersion.init), available: DebianVersion(available)) })[0]
    }

    @Test func `what matters most comes first, under the name people know`() {
        let families = [
            family(["zstd"], from: "1", to: "2"), family(["openssl", "libssl3"], from: "3.0.20", to: "3.0.22"), family(["proxmox-kernel-helper"], from: "8", to: "9"),
            family(["proxmox-kernel-6.8.12-43-pve-signed"], from: nil, to: "6.8.12-43"),
        ].byImportance
        #expect(families.map(\.words.title) == ["Noyau Linux", "OpenSSL", "proxmox-kernel-helper", "zstd"])
        #expect(families[0].step == "Nouveau   6.8.12-43")
        #expect(families[1].detail == "libssl3, openssl" || families[1].detail == "openssl, libssl3")
        #expect(family(["bind9-host"], from: "1:9.18.28-1", to: "1:9.18.49-1").step == "9.18.28-1 → 9.18.49-1")
    }

    @Test func `the news tell flaws once, and when the server has to restart`() {
        let kernel = family(["proxmox-kernel-6.8"], from: "6.8.12-4", to: "6.8.12-43", origin: "Proxmox")
        let families = [kernel, family(["libssl3"], from: "1", to: "2"), family(["zstd"], from: "1", to: "2")]
        let news = UpdateNews(families: families, flaws: ["proxmox-kernel-6.8": ["CVE-1", "CVE-2"], "libssl3": ["CVE-2"], "zstd": []], software: nil)
        #expect(news.flawCount == 2 && news.families(about: .flaws).count == 2 && news.families(about: .restart) == [kernel])
        #expect(news.restart == .later(kernel: "6.8.12-43"))
        #expect(UpdateNews(families: [families[2]], flaws: [:], software: nil).restart == .needless)
        // Installed, and not running yet: nothing left to install changes that.
        let software = HostSoftware(components: [.init(name: "proxmox-kernel-6.8.12-43-pve-signed", version: DebianVersion("6.8.12-43"))], runningKernel: "6.8.12-4-pve")
        #expect(UpdateNews(families: [], flaws: [:], software: software).restart == .awaited(kernel: "6.8.12-43"))
    }

    @Test func `a source without its subscription stops every search until it is left`() async throws {
        let session = session()
        let link = session.link.parts.updates
        try await session.end(of: link.searchUpdates(for: "aris"))
        let before = try await link.packageSources(of: "aris")
        #expect(SourceTrouble(in: before, hasSubscription: false) == nil)

        let enterprise = try #require(before.sources.first { $0.title == "Proxmox VE, avec abonnement" })
        try await link.turn(enterprise, on: true, of: "aris", among: before)
        let ceph = try #require(try await link.packageSources(of: "aris").offers.first { $0.handle == "ceph-quincy-enterprise" })
        try await link.add(ceph, to: "aris")
        let free = try #require(try await link.packageSources(of: "aris").sources.first { $0.title == "Proxmox VE, sans abonnement" })
        try await link.turn(free, on: false, of: "aris", among: link.packageSources(of: "aris"))
        #expect(SourceTrouble(in: try await link.packageSources(of: "aris"), hasSubscription: false) == .subscriptionMissing)
        #expect(SourceTrouble(in: try await link.packageSources(of: "aris"), hasSubscription: true) == nil)
        await #expect(throws: ProxmoxError.rejected("command 'apt-get update' failed: exit code 100")) { try await session.end(of: link.searchUpdates(for: "aris")) }

        try await link.leaveSubscriptionSources(of: "aris")
        let after = try await link.packageSources(of: "aris")
        #expect(after.sources.filter { $0.isOn && $0.needsSubscription }.isEmpty)
        #expect(after.sources.filter(\.isOn).map(\.title).filter { $0.hasSuffix("sans abonnement") } == ["Proxmox VE, sans abonnement", "Ceph Quincy, sans abonnement"])
        try await session.end(of: link.searchUpdates(for: "aris"))
    }

    @Test func `a search that fails says whose fault it is`() {
        #expect(SearchFailure.reason(in: ["Hit:1 http://deb.debian.org bookworm InRelease", "Err:2 https://enterprise.proxmox.com/debian/pve bookworm InRelease", "  401  Unauthorized [IP: 192.0.2.7 443]"]) == "enterprise.proxmox.com\u{00A0}: 401 Unauthorized")
        #expect(SearchFailure.reason(in: ["Reading package lists...", "E: Could not get lock /var/lib/apt/lists/lock"]) == "Could not get lock /var/lib/apt/lists/lock")
        #expect(SearchFailure.reason(in: ["starting apt-get update"]) == nil)
    }

    @Test func `the packages of a source go with it`() async throws {
        let session = session()
        let link = session.link.parts.updates
        let known = try await link.packageSources(of: "aris")
        try await link.turn(try #require(known.sources.first { $0.title == "tailscale.com" }), on: false, of: "aris", among: known)
        #expect(try await link.updates(of: "aris").contains { $0.name == "tailscale" })
        try await session.end(of: link.searchUpdates(for: "aris"))
        #expect(try await !link.updates(of: "aris").contains { $0.name == "tailscale" })
    }

    @Test func `sources are called by what they bring`() {
        func title(_ address: String, _ suite: String, _ component: String, origin: String? = nil) -> String {
            PackageSource(file: "f", index: 0, addresses: [address], suites: [suite], components: [component], isOn: true, origin: origin).title
        }
        #expect(title("http://security.debian.org", "bookworm-security", "main", origin: "Debian") == "Debian, sécurité")
        #expect(title("http://deb.debian.org/debian", "bookworm", "main", origin: "Debian") == "Debian")
        #expect(title("http://download.proxmox.com/debian/ceph-squid", "bookworm", "no-subscription", origin: "Proxmox") == "Ceph Squid, sans abonnement")
        #expect(title("http://download.proxmox.com/debian/pve", "bookworm", "pvetest", origin: "Proxmox") == "Proxmox VE, versions d’essai")
        #expect(title("https://pkgs.tailscale.com/stable/debian", "bookworm", "main") == "tailscale.com")
        let trial = PackageSource(file: "f", index: 0, addresses: ["http://download.proxmox.com/debian/pve"], suites: ["bookworm"], components: ["pvetest"], isOn: true, origin: "Proxmox", remarks: ["old suite 'x' configured!"])
        #expect(trial.warnings == ["x est une ancienne version de Debian", "Des versions qui n’ont pas fini d’être essayées"])
        #expect(SourceRemark.french("old suite 'bullseye' configured!") == "bullseye est une ancienne version de Debian")
        #expect(SourceRemark.french("something new") == "something new")
    }

    @Test func `the desk reads what changes, one package after the other`() async throws {
        let session = session()
        let desk = UpdatesDesk(session, node: "aris")
        await desk.load()
        let families = try #require(desk.families.value)
        #expect(families.count == 120 && families.first?.words.title == "Noyau Linux" && desk.inspection == .under(0))
        await desk.readChangelogs()
        #expect(desk.inspection == .over && desk.news.flawCount == 10 && desk.news.flawed.first == families[0])
        #expect(desk.lastSearch != nil && desk.hasSubscription == false)
    }

    @Test func `an installation is found again when its page comes back`() async throws {
        let (first, second) = (session(), session())
        let snapshot = try await first.link.snapshot()
        let host = Host(session: first, snapshot: snapshot)
        #expect(UpdatesDesk.desk(for: host) === UpdatesDesk.desk(for: host))
        #expect(UpdatesDesk.desk(for: Host(session: second, snapshot: snapshot)) !== UpdatesDesk.desk(for: host))
    }
}

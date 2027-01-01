import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct HostSystemTests {
    private func session() -> ServerSession { ServerSession(name: "aris", link: RecordedLink(pace: 0)) }

    @Test func `what is broken comes before what runs`() {
        let services = [HostService(id: "corosync", state: .stopped), HostService(id: "cron", state: .running), HostService(id: "unknown-one", state: .running), HostService(id: "postfix", state: .failed), HostService(id: "pveproxy", state: .running)]
        // One server alone has no use for corosync. Several do.
        #expect(services.byConcern(among: 1).map(\.id) == ["postfix", "pveproxy", "cron", "unknown-one", "corosync"])
        #expect(services.byConcern(among: 2).map(\.id) == ["postfix", "corosync", "pveproxy", "cron", "unknown-one"])
        #expect(services[2].words.title == "unknown-one")
        // What would shut the door says so.
        #expect(["sshd", "tailscaled", "pveproxy", "corosync"].allSatisfy { HostService(id: $0, state: .running).words.loss.count > 40 })
    }

    @Test func `a service stops, says it in the journal, and the essential ones refuse`() async throws {
        let session = session()
        let link = session.link.parts.system
        let start = try await link.journal(of: "aris", JournalQuery(service: "sshd"), after: nil)
        #expect(start.lines.allSatisfy { $0.program == "sshd" } && !start.lines.isEmpty)
        try await session.end(of: link.give(.stop, to: "sshd", on: "aris"))
        #expect(try await link.services(of: "aris").first { $0.id == "sshd" }?.state == .stopped)
        let next = try await link.journal(of: "aris", JournalQuery(service: "sshd"), after: start.end)
        #expect(next.lines.map(\.message) == ["Stopped sshd.service - OpenBSD Secure Shell server."])
        await #expect(throws: ProxmoxError.self) { try await session.end(of: link.give(.stop, to: "pveproxy", on: "aris")) }
        try await session.end(of: link.give(.reload, to: "pveproxy", on: "aris"))
    }

    @Test func `a period of the journal starts and ends on the clock of the host`() throws {
        let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let now = Date(timeIntervalSince1970: 1_798_300_000)
        let day = JournalPeriod.date(now).query(for: nil, zone: zone, now: now)
        #expect(day.since == Date(timeIntervalSince1970: 1_798_297_200) && day.until == Date(timeIntervalSince1970: 1_798_383_600))
        #expect(JournalPeriod.live.query(for: nil, zone: zone, now: now).since == nil)
        // One service may have been silent for hours.
        #expect(JournalPeriod.live.query(for: "sshd", zone: zone, now: now).since == now.addingTimeInterval(-86_400))
    }

    @Test func `the words of a line tell how grave it is`() {
        func tone(_ message: String) -> LogLine.Tone { JournalLine(day: "Dec 27", time: "", program: "x", message: message).tone }
        #expect(tone("Failed password for root") == .failure && tone("unable to read tail") == .warning && tone("no errors found") == .plain && tone("worker started") == .plain)
        #expect(JournalLine(day: "Jan  1", time: "", program: "", message: "").frenchDay == "1er janvier" && JournalLine(day: "Dec 27", time: "", program: "", message: "").frenchDay == "27 décembre")
    }

    @Test func `a hosts file that loses its own server is said to be dangerous`() {
        #expect(HostsCheck("192.168.1.125 aris.lan aris\n", of: "aris").danger == nil)
        #expect(HostsCheck("127.0.1.1 aris\n", of: "aris").danger?.contains("127.0.1.1") == true)
        let broken = HostsCheck("192.168.1.300 nas\n", of: "aris")
        #expect(broken.danger != nil && broken.faults == ["Ligne 1\u{00A0}: « 192.168.1.300 » n’est pas une adresse"])
    }

    @Test func `a zone is found by its city, and an offset is written as people do`() {
        #expect(ZoneName.matching("tahi", before: ["Europe/Paris"]).map(\.id) == ["Pacific/Tahiti"])
        #expect(ZoneName.matching("", before: ["Asia/Tokyo"]).first?.city == "Tokyo")
        #expect(ZoneName("Asia/Kolkata").offset == "UTC+5:30" && ZoneName("UTC").offset == "UTC" && ZoneName("America/Argentina/Buenos_Aires").city == "Buenos Aires")
        #expect(HostClock(zone: "UTC", lead: 0.6).difference == "À l’heure de ce Mac" && HostClock(zone: "UTC", lead: -200).difference == "\(Duration.seconds(200).coarse) de retard sur ce Mac")
    }

    @Test func `an order is ready once every domain can be proved`() {
        var plan = OrderPlan(order: CertificateOrder(domains: [.init(name: "aris.lan")]))
        #expect(!plan.isReady(terms: nil, hasAgreed: false))
        plan.order.domains = [.init(name: "*.example.org")]
        #expect(plan.check(plan.order.domains[0]) == .wrong("Seul le DNS peut prouver une étoile"))
        plan.proveByNewDNS(0, besides: [DomainProof(id: "dns", provider: "cf")])
        #expect(plan.usedDrafts.map(\.id) == ["dns2"] && !plan.isReady(terms: nil, hasAgreed: false))
        plan.drafts[0].provider = "ovh"
        plan.drafts[0].secrets = ["OVH_AK": "k"]
        #expect(plan.isReady(terms: nil, hasAgreed: false))
        // Called after who holds it once it is sent.
        let named = plan.named(besides: ["standalone", "ovh"])
        #expect(named.drafts.map(\.id) == ["ovh-2"] && named.order.domains[0].proof == "ovh-2")
        plan.request = AccountRequest(contact: "a@example.org", authority: OrderPlan.usualAuthority)
        let terms = AuthorityTerms(address: "https://example.org/terms")
        #expect(!plan.isReady(terms: terms, hasAgreed: false) && plan.isReady(terms: terms, hasAgreed: true))
    }

    @Test func `a certificate is ordered with a new account, and given back`() async throws {
        let session = session()
        let link = session.link.parts.system
        var order = try await link.certificateOrder(of: "aris")
        order.domains = [.init(name: "pve.example.org")]
        try await link.write(order, of: "aris")
        await #expect(throws: ProxmoxError.self) { try await session.end(of: link.orderCertificate(for: "aris")) }
        try await session.end(of: link.open(AccountRequest(contact: "a@example.org", authority: OrderPlan.usualAuthority)))
        try await session.end(of: link.orderCertificate(for: "aris"))
        #expect(try await link.certificates(of: "aris").shown?.issuer == "Let's Encrypt")
        try await session.end(of: link.revokeCertificate(of: "aris"))
        #expect(try await link.certificates(of: "aris").shown?.isOwn == false)
    }

    @Test func `a private key and a certificate are told apart`() {
        let (certificate, key) = ("-----BEGIN CERTIFICATE-----\nTUlJ\n-----END CERTIFICATE-----", "-----BEGIN EC PRIVATE KEY-----\nTUlJ\n-----END EC PRIVATE KEY-----")
        #expect(PEM.isCertificate(certificate) && !PEM.isCertificate(key) && PEM.isKey(key) && !PEM.isKey(certificate))
        #expect(!PEM.isKey("-----BEGIN ENCRYPTED PRIVATE KEY-----\nTUlJ\n-----END ENCRYPTED PRIVATE KEY-----"))
    }

    @Test func `the prefix of network cards is for single cards`() {
        #expect(SystemChecks.cardPrefix("BC:24:11") == .valid && SystemChecks.cardPrefix("BC:2") == .unfinished("Une à trois paires, comme BC:24:11"))
        #expect(SystemChecks.cardPrefix("01:02:03") == .wrong("Le deuxième caractère doit être 0, 2, 4, 6, 8, A, C ou E"))
        #expect(SystemChecks.network("10.0.0.0/24") == .valid && SystemChecks.network("fd00::/64") == .valid && !SystemChecks.network("10.0.0.0").isAcceptable)
        #expect(SystemChecks.subscriptionKey("pve1c-01") == .unfinished("Elle a seize caractères") && !SystemChecks.subscriptionKey("pbs1c").isAcceptable && SystemChecks.mail("moi@") != .valid)
        var options = ServerOptions()
        options[limit: .restore] = 100 * 1024
        options.firstNumber = 200
        #expect(options.limits == ["Restauration \(Amount.text(100 << 20))/s"] && options.numbers == "À partir de 200")
    }
}

import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct SummaryTests {
    private let now = Date(timeIntervalSince1970: 1_798_410_900)

    private func machine(_ state: (Machine.Load) -> Machine.State, kind: Machine.Kind = .virtualMachine, memory: Int64 = 8 << 30, disk: Int64? = nil, lock: String? = nil) -> Machine {
        let load = Machine.Load(processor: 0.056, memory: memory, memoryOnHost: memory, disk: disk, uptime: .seconds(60), received: 0, sent: 0)
        return Machine(
            id: 110, node: "aris", kind: kind, name: "web", state: state(load), limits: .init(cores: 6, memory: 10 << 30, disk: 80 << 30), tags: [], lock: lock
        )
    }

    /// Two minutes, the second one half as busy.
    private var lastHour: [UsageSample] {
        [(-60.0, 4096.0), (0, 2048)].map { shift, received in
            UsageSample(
                date: now.addingTimeInterval(shift), processor: 0, memory: Usage(used: 0, total: 1), received: received, sent: 100, read: 0, written: received
            )
        }
    }

    private func words(_ metric: Metric, _ machine: Machine, _ samples: [UsageSample]? = nil) -> String {
        let figure = UsageFigure(metric, of: machine, lastHour: samples ?? lastHour, now: now)
        let share = figure.share.map { String(Int(($0 * 100).rounded())) } ?? "-"
        return "\(figure.value) | \(figure.note) | \(share)".replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test func `what a machine that is on takes`() {
        let machine = machine(Machine.State.running)
        #expect(words(.processor, machine) == "5,6 % | sur 6 cœurs | 6")
        #expect(words(.memory, machine) == "8 Go | sur 10 Go | 80")
        // Compared to the busiest minute of the hour.
        #expect(words(.network, machine) == "2 Ko/s | reçus, 100 o/s envoyés | 50")
        #expect(words(.disk, machine) == "2 Ko/s | écrits, 0 o/s lus | 50")
    }

    @Test func `what a machine takes on the server is said when it is not what it sees itself`() {
        let load = Machine.Load(processor: 0, memory: 2 << 30, memoryOnHost: 9 << 30, disk: nil, uptime: .seconds(60), received: 0, sent: 0)
        let limits = Machine.Limits(cores: 6, memory: 10 << 30, disk: 1)
        let machine = Machine(id: 110, node: "aris", kind: .virtualMachine, name: "web", state: .running(load), limits: limits, tags: [], lock: nil)
        #expect(UsageFigure(.memory, of: machine, lastHour: [], now: now).reference == "9\u{00A0}Go pris sur le serveur")
        #expect(UsageFigure(.memory, of: self.machine(Machine.State.running), lastHour: [], now: now).reference == nil)
    }

    @Test func `only a container tells how full its disk is`() {
        #expect(words(.disk, machine(Machine.State.running, kind: .container, disk: 20 << 30)) == "20 Go | sur 80 Go | 25")
    }

    @Test func `a paused machine holds its memory and does nothing`() {
        let machine = machine(Machine.State.paused)
        #expect(words(.memory, machine) == "8 Go | sur 10 Go | 80")
        #expect(words(.network, machine) == "0 o/s | machine en pause | 0")
        #expect(words(.disk, machine) == "0 o/s | machine en pause | 0")
    }

    @Test func `a machine that is off takes nothing but its disk`() {
        let machine = machine { _ in .stopped }
        #expect(words(.processor, machine) == "0 % | sur 6 cœurs | 0")
        #expect(words(.memory, machine) == "0 o | sur 10 Go | 0")
        #expect(words(.network, machine) == "0 o/s | machine éteinte | 0")
        #expect(words(.disk, machine) == "80 Go | au total | -")
    }

    @Test func `a sleeping machine and a template are not simply off`() {
        #expect(words(.network, machine({ _ in .stopped }, lock: "suspended")) == "0 o/s | machine en veille | 0")
        #expect(words(.network, machine { _ in .template }) == "0 o/s | ne s’allume jamais | 0")
        #expect(machine { _ in .template }.silence == "Un modèle ne s’allume jamais")
        #expect(machine { _ in .stopped }.silence == "Éteinte pendant toute la période")
        #expect(machine(Machine.State.running).silence == "Aucune mesure pour l’instant")
    }

    @Test func `a machine that has just started has not been measured, whatever its history says`() {
        let machine = machine(Machine.State.running, memory: 0)
        #expect(words(.processor, machine) == "– | sur 6 cœurs | 0")
        #expect(words(.memory, machine) == "– | sur 10 Go | 0")
        #expect(words(.network, machine) == "– | pas encore mesuré | -")
        #expect(words(.disk, machine) == "80 Go | au total | -")
        #expect(machine.isMeasured == false)
    }

    @Test func `an old measure is not the present`() {
        let old = lastHour.map { UsageSample(date: $0.date.addingTimeInterval(-600), processor: 0, memory: $0.memory, received: $0.received, sent: 0, read: 0, written: 0) }
        #expect(words(.network, machine(Machine.State.running), old) == "– | aucune mesure récente | -")
        #expect(words(.disk, machine(Machine.State.running), []) == "– | aucune mesure récente | -")
    }

    @Test func `nobody knows about a machine whose server does not answer`() {
        #expect(words(.memory, machine { _ in .unknown }) == "– | pas de nouvelles du serveur | -")
    }

    @Test func `a setup in a few words`() {
        let virtual = Configuration([
            "sockets": "2", "cores": "4", "cpu": "host", "cpulimit": "1.5", "memory": "16384", "balloon": "2048", "scsi0": "local-lvm:vm-110-disk-1,size=80G",
            "ide2": "local:iso/debian.iso,media=cdrom,size=600M", "efidisk0": "local-lvm:vm-110-disk-0,size=4M",
        ])
        #expect(virtual.processorWords(for: .virtualMachine) == "2 × 4\u{00A0}cœurs, host, limite 1,5")
        #expect(virtual.memoryWords(for: .virtualMachine) == "2\u{00A0}Go à 16\u{00A0}Go")
        #expect(virtual.diskWords == "80\u{00A0}Go sur local-lvm")

        let container = Configuration(["memory": "512", "swap": "0", "rootfs": "local-lvm:vm-109-disk-0,size=32G", "mp0": "nas:vm-109-disk-1,mp=/srv,size=8G"])
        #expect(container.processorWords(for: .container) == "Tous ceux de l’hôte")
        #expect(container.memoryWords(for: .container) == "512\u{00A0}Mo")
        #expect(container.memoryWords(for: .container, swap: Usage(used: 188 << 20, total: 512 << 20)) == "512\u{00A0}Mo, swap 188 / 512\u{00A0}Mo")
        #expect(container.diskWords == "2 disques, 40\u{00A0}Go")
    }

    @Test func `a card in a few words`() {
        let configuration = Configuration(["net0": "name=eth0,bridge=vmbr0,tag=20", "net1": "name=eth1"])
        #expect(configuration.networkCards(in: .container).map(\.words) == ["eth0 sur vmbr0, VLAN 20", "eth1, sans pont"])
    }

    @Test(arguments: [("web", true), ("_a+b.c-2", true), ("", false), ("-web", false), ("mon/tag", false), ("été", false)])
    func `a tag is what Proxmox takes`(name: String, isValid: Bool) {
        #expect(TagName.isValid(name) == isValid)
    }

    @Test func `tags are added all together or not at all, and never twice`() {
        #expect(TagName.adding(" web, prod;nuit ", to: ["home"]) == ["home", "web", "prod", "nuit"])
        #expect(TagName.adding("Home web", to: ["home"]) == ["home", "web"])
        #expect(TagName.adding("web, mon/tag", to: ["home"]) == nil)
        #expect(TagName.adding(" , ", to: ["home"]) == nil)
    }

    @Test func `what is wrong with a tag is said`() {
        #expect(TagName.check("") == .empty)
        #expect(TagName.check("web, prod") == .valid)
        #expect(TagName.check("web, -prod") == .wrong("Une étiquette commence par une lettre ou un chiffre"))
        #expect(TagName.check("été") == .wrong("Pas d’accent, ni de signe autre que _\u{00A0}-\u{00A0}+\u{00A0}."))
    }
}

struct NoteTests {
    private func outline(_ source: String) -> [String] {
        NoteBlock.blocks(of: source).map { block in
            let text = block.texts.map { String($0.characters) }.joined(separator: " | ")
            return switch block.kind {
            case .title(let level): "h\(level) \(text)"
            case .paragraph: text
            case .item(let marker, let depth): "\(String(repeating: "  ", count: depth))\(marker) \(text)"
            case .quote: "> \(text)"
            case .code: "`\(text)`"
            case .row(let isHeading): "\(isHeading ? "th" : "td") \(text)"
            case .pause: "pause"
            }
        }
    }

    private func links(_ source: String) -> [String] {
        NoteBlock.blocks(of: source).flatMap(\.texts).flatMap { text in text.runs.compactMap { $0.link?.absoluteString } }
    }

    @Test func `Markdown is cut into what can be drawn`() {
        let source = "# Titre\nune ligne\nune autre\n\n- a\n  - b\n\n1. c\n2. d\n\n> cite\n\n```\nls\ncd /\n```\n\n---\n\n| x | y |\n|---|---|\n| 1 | 2 |"
        #expect(outline(source) == [
            "h1 Titre", "une ligne\nune autre", "• a", "  • b", "1. c", "2. d", "> cite", "`ls\ncd /`", "pause", "th x | y", "td 1 | 2",
        ])
    }

    @Test func `an address is a link even without its scheme`() {
        let found = links("Voir accueil.example.org, https://a.fr/b et [ici](https://c.fr).")
        // macOS chooses the scheme that is missing: `http` up to version 27.0, `https` since.
        #expect(["http://accueil.example.org", "https://accueil.example.org"].contains(found.first))
        #expect(found.dropFirst() == ["https://a.fr/b", "https://c.fr"])
        #expect(links("docker-compose.yml et 192.168.1.4").isEmpty)
    }

    @Test func `the HTML of installation scripts says what it has to say`() {
        let source = """
        <div align='center'>
          <a href='https://Helper-Scripts.com' target='_blank'>
            <img src='https://example.com/logo.png' alt='Logo'/>
          </a>
          <h2 style='font-size: 24px;'>Jellyfin LXC</h2>
          <span><i class="fa"></i> <a href='https://github.com/x'>GitHub</a></span>
        </div>
        """
        #expect(outline(source) == ["h2 Jellyfin LXC", "GitHub"])
        #expect(links(source) == ["https://github.com/x"])
    }

    @Test func `what only looks like HTML stays`() {
        #expect(outline("ssh root@<adresse>") == ["ssh root@<adresse>"])
        #expect(outline("<adresse>\n\na < b") == ["<adresse>\n", "a < b"])
    }

    @Test func `a long note opens on its beginning, a short one is whole`() {
        let long = NoteBlock.blocks(of: (1...30).map { "Paragraphe numéro \($0), assez long pour compter." }.joined(separator: "\n\n"))
        let opening = NoteBlock.opening(of: long)
        #expect(opening.count > 2 && opening.count < 12)
        #expect(NoteBlock.opening(of: Array(long.prefix(3))).count == 3)
        #expect(NoteBlock.opening(of: []).isEmpty)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct InsideTests {
    /// What is seen first.
    private func firstSight(of machine: Machine, by link: RecordedLink) async -> Inside? {
        let (sights, sight) = AsyncStream.makeStream(of: Inside.self)
        let watch = Task { await Inside.watch(machine, by: link) { sight.yield($0) } }
        defer { watch.cancel() }
        for await first in sights { return first }
        return nil
    }

    private func machine(_ id: Machine.ID, of link: RecordedLink) async throws -> Machine {
        try #require(await link.snapshot().machines.first { $0.id == id })
    }

    @Test func `the agent of a virtual machine says how full it is`() async throws {
        let link = RecordedLink(pace: 0)
        let report = try #require(await firstSight(of: machine(110, of: link), by: link)?.report)
        #expect(report.fileSystems.first?.path == "/")
        #expect(report.system?.hasPrefix("Debian") == true)
    }

    @Test func `a machine that has been on for long and says nothing is silent`() async throws {
        let link = RecordedLink(pace: 0)
        let machine = try await machine(110, of: link)
        let setup = try await link.setup(of: machine)
        var without = setup.next
        without[.usesGuestAgent] = false
        _ = try await link.apply(ConfigurationChange(from: setup.next, to: without), to: machine, digest: setup.digest)
        // Proxmox only takes that away from it at its next start.
        _ = try await link.outcome(of: link.launch(.power(.reboot), on: machine))
        #expect(try await link.guestReport(of: machine) == nil)
        #expect(await firstSight(of: machine, by: link) == .silent)
    }
}

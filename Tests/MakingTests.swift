import Foundation
import ProxmoxKit
import Testing
@testable import Trame

/// From « Créer » to the machine that is there, on the copy of the server.
struct MakingTests {
    private static let template = SystemSource.stored("local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst")

    private func session(pace: Double = 0) async -> ServerSession {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: pace))
        await session.refresh()
        return session
    }

    private func prepare(_ draft: NewMachine, from source: SystemSource = template, number: String = "102", startsAfter: Bool = true) {
        draft.node = "aris"
        draft.begin(with: source, proposing: Configuration([
            "unprivileged": "1", "features": "nesting=1", "cmode": "shell", "cores": "1", "memory": "512", "swap": "512",
            "rootfs": "local-lvm:8", "net0": "name=eth0,bridge=vmbr0,ip=dhcp",
        ]))
        (draft.number, draft.startsAfter) = (number, startsAfter)
        draft.file[.name(of: .container)] = "web"
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<2000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        try #require(condition())
    }

    @Test func `the machine is made, started, and the window ends on its console`() async throws {
        let (session, navigator) = (await session(), Navigator(server: "aris", memory: nil))
        prepare(session.workshop.draft)
        session.workshop.makeDraft(in: session, followedBy: navigator)
        #expect(navigator.place.subject == .machine(102))
        #expect(session.workshop.making(of: 102)?.machine.name == "web")
        // The form has made way for a new one.
        #expect(!session.workshop.draft.isWorthKeeping)
        try await wait { session.workshop.makings.isEmpty && session.snapshot?.machine(102)?.load != nil }
        #expect(session.snapshot?.machine(102)?.name == "web")
        #expect(navigator.tab == .console)
        let setup = try await session.link.setup(of: #require(session.snapshot?.machine(102)))
        #expect(setup.current[.isUnprivileged])
    }

    @Test func `a system that is not there is fetched first`() async throws {
        let (session, navigator) = (await session(), Navigator(server: "aris", memory: nil))
        let alpine = try #require(try await session.link.containerTemplates(for: "aris").first { $0.id.hasPrefix("alpine") })
        let storage = try #require(session.snapshot?.storages.first { $0.name == "local" })
        prepare(session.workshop.draft, from: .download(.template(alpine.id), to: storage), startsAfter: false)
        session.workshop.makeDraft(in: session, followedBy: navigator)
        try await wait { session.workshop.makings.isEmpty }
        #expect(session.snapshot?.machine(102)?.state == .stopped)
        #expect(navigator.tab == .summary)
        #expect(try await session.link.volumes(on: storage).contains { $0.id == "local:vztmpl/\(alpine.id)" })
    }

    @Test func `what Proxmox refuses brings the form back as it was`() async throws {
        let (session, navigator) = (await session(), Navigator(server: "aris", memory: nil))
        let draft = session.workshop.draft
        prepare(draft)
        // That storage does not take the disks of containers.
        draft.file["rootfs"] = "local:8"
        session.workshop.makeDraft(in: session, followedBy: navigator)
        try await wait { if case .failed = session.workshop.makings.first?.stage { true } else { false } }
        #expect(session.snapshot?.machine(102)?.load == nil)
        try session.workshop.giveUp(#require(session.workshop.makings.first))
        #expect(session.workshop.draft === draft)
        #expect(session.workshop.draft.name == "web")
        #expect(navigator.place.subject == .newMachine)
    }

    @Test func `stopping it leaves nothing on the server`() async throws {
        let (session, navigator) = (await session(pace: 0.2), Navigator(server: "aris", memory: nil))
        prepare(session.workshop.draft)
        session.workshop.makeDraft(in: session, followedBy: navigator)
        try await wait { if case .working(.make, .some) = session.workshop.makings.first?.stage { true } else { false } }
        try session.workshop.stop(#require(session.workshop.makings.first), in: session)
        try await wait { session.workshop.makings.isEmpty }
        await session.refresh()
        #expect(session.listed?.machine(102) == nil)
        #expect(session.workshop.draft.name == "web")
    }

    @Test func `somebody who has gone elsewhere is left where they are`() async throws {
        let (session, navigator) = (await session(), Navigator(server: "aris", memory: nil))
        prepare(session.workshop.draft)
        session.workshop.makeDraft(in: session, followedBy: navigator)
        navigator.open(.machine(110), tab: .hardware)
        try await wait { session.workshop.makings.isEmpty }
        #expect(navigator.place.subject == .machine(110))
        #expect(navigator.tab == .hardware)
    }
}

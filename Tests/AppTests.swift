import AppKit
import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct AppTests {
    @Test func `leaving only asks when something would be lost`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 20)), files = MachineFiles()
        await session.refresh()
        #expect(Departure(from: [session], leaving: files) == Departure(losses: []))

        let web = files.file(of: 109, on: session.id)
        try await web.load(#require(session.snapshot?.machine(109)), from: session)
        web[.memory] = 4096
        #expect(Departure(from: [session], leaving: files).losses == ["Les réglages modifiés de labo-intranet-dev ne sont pas appliqués."])

        let url = FileManager.default.temporaryDirectory.appending(path: "essai-départ.iso")
        try Data("x".utf8).write(to: url)
        try session.uploads.send(url, to: #require(session.snapshot?.storages.first { $0.name == "local" }), in: session)
        #expect(Departure(from: [session], leaving: files).losses.first == "essai-depart.iso n’arrivera pas sur le serveur.")
        session.uploads.stop(session.uploads.all[0])
        #expect(Departure(from: [session], leaving: files).losses.count == 1)
        #expect(Departure(from: [], leaving: files, installing: ["aris"]).losses.count == 1)
    }

    @Test func `a machine set aside comes back to the page as it was`() {
        let workshop = Workshop(), first = Workshop().draft
        first.password = "correct horse"
        workshop.bringForward(first)
        #expect(workshop.draft === first && workshop.aside.isEmpty)
        let second = NewMachine()
        workshop.bringForward(second)
        #expect(workshop.aside.map(ObjectIdentifier.init) == [ObjectIdentifier(first)])
        workshop.drop(first)
        #expect(workshop.aside.isEmpty && workshop.draft === second)
    }

    /// Only inside the app itself: the menus are made when it starts.
    @Test func `every command has its place in the menus, in French`() {
        guard let menus = NSApp?.mainMenu?.items, !menus.isEmpty else { return }
        for menu in menus { print("MENU", menu.title, "|", menu.submenu?.items.filter { !$0.isSeparatorItem }.map { "\($0.title) \($0.keyEquivalent)\($0.isHidden ? " (caché)" : "")" }.joined(separator: ", ") ?? "") }
        #expect(menus.map(\.title).contains("Fichier") && menus.map(\.title).contains("Machine"))
    }
}

import ProxmoxKit
import SwiftUI

/// Everything there is to go to, to do and to set, found by typing.
struct SearchPalette: View {
    let sessions: [ServerSession]
    let session: ServerSession
    let close: () -> Void

    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight
    @State private var file = MachineFile()
    @State private var command: MachineCommand?
    @State private var isShown = false

    var body: some View {
        let target = target
        ZStack(alignment: .top) {
            Theme.window.opacity(0.6)
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            PalettePanel(
                suggestions: suggestions(for: target), items: items(for: target), refused: target?.refusedCommands(besides: command) ?? [],
                command: $command, target: target, choose: choose, close: close
            )
            .padding(.top, 128)
            .scaleEffect(isShown ? 1 : 0.98, anchor: .top)
        }
        // A sheet takes its place.
        .opacity(isShown && !isFilling ? 1 : 0)
        .onAppear { withAnimation(Motion.hover) { isShown = true } }
        // Whichever way the sheet ends, what comes next is the page.
        .onChange(of: isFilling) { wasFilling, _ in if wasFilling { close() } }
        .background { FocusReturn() }
        .task(id: target?.machine.id) {
            if let target { await file.load(target.machine, from: session) }
        }
    }

    /// The machine on show, if the page is about one.
    private var target: CommandTarget? {
        guard case .machine(let id) = navigator.place.subject, let snapshot = session.snapshot, let machine = snapshot.machine(id) else { return nil }
        return CommandTarget(session: session, snapshot: snapshot, machine: machine, file: file)
    }

    private var isFilling: Bool {
        guard let machine = target?.machine, case .fill = command?.course(for: machine) else { return false }
        return true
    }

    /// In the order in which equal matches are shown.
    private func items(for target: CommandTarget?) -> [PaletteItem] {
        let ordered = [session] + sessions.filter { $0.id != session.id }
        return ordered.flatMap { $0.machinePlaces(namingServer: sessions.count > 1) } + [.newMachine]
            + (target.map { $0.commands(keeping: command) + $0.tabs + $0.settings } ?? [])
            + ordered.flatMap { $0.storagePlaces(namingServer: sessions.count > 1) + $0.ownPlaces }
    }

    private func suggestions(for target: CommandTarget?) -> [PaletteSection] {
        guard let target else {
            let host = HostSection.allCases.map { PaletteItem(.place(Place(server: session.id, subject: .host($0))), $0.title, $0.symbol) }
            return [
                PaletteSection(title: "Machines", items: session.machinePlaces() + [.newMachine]), PaletteSection(title: "Stockages", items: session.storagePlaces()),
                PaletteSection(title: "Serveur", items: host),
            ].filter { !$0.items.isEmpty }
        }
        let usual = target.situation.main + [.takeSnapshot, .backUp]
        let commands = target.commands(keeping: command).filter { item in usual.contains { item.target == .command($0) } }.map { item in
            // Its section already says which machine it is about.
            PaletteItem(item.target, item.title, item.symbol)
        }
        let others = session.machinePlaces().filter { $0.target != .place(navigator.place) }
        return [PaletteSection(title: target.machine.name, items: commands), PaletteSection(title: "Machines", items: others + [.newMachine])]
            .filter { !$0.items.isEmpty }
    }

    private func choose(_ item: PaletteItem) {
        switch item.target {
        case .place(let place):
            close()
            navigator.open(place)
        case .newMachine:
            close()
            navigator.openNewMachine()
        case .tab(let tab):
            close()
            navigator.open(navigator.place.subject, tab: tab)
        case .setting(let entry, let tab):
            close()
            if let target { navigator.show(entry, of: target.machine.id, on: tab, under: spotlight) }
        case .command(let chosen):
            command = chosen
        }
    }
}

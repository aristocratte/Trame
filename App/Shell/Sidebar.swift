import ProxmoxKit
import SwiftUI

/// Which server, and what it holds. Whatever is chosen here is what the page is about.
struct Sidebar: View {
    let session: ServerSession

    @Environment(Navigator.self) private var navigator
    @Environment(MachineFiles.self) private var files
    @Environment(\.addStorage) private var addStorage

    @AppStorage("sidebar.machines") private var showsMachines = true
    @AppStorage("sidebar.storages") private var showsStorages = true
    @AppStorage("sidebar.host") private var showsHost = true
    @State private var position = ScrollPosition(idType: Place.Subject.self)
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                ServerSwitcher(current: session.id) { navigator.open(Place(server: $0, subject: .server)) }
                RootLock(gate: session.rootGate)
                IconButton(symbol: "magnifyingglass", title: "Rechercher (⌘K)", isFilled: false) { navigator.isSearching = true }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    row(.server, "Vue d’ensemble", "square.grid.2x2")
                    if let snapshot = session.snapshot { groups(of: snapshot) }
                }
                .padding(.horizontal, 10)
                .animation(Motion.layout, value: navigator.place)
            }
            .scrollIndicators(.never)
            .contentMargins(.bottom, 12, for: .scrollContent)
            .scrollPosition($position)
            // There are no rows before the server has answered.
            .onChange(of: Arrival(stop: Stop(navigator), hasRows: session.snapshot != nil), initial: true) { reveal() }
            let running = session.tasks.count(where: \.isRunning)
            row(.tasks, "Toutes les tâches", "list.bullet", tint: running > 0 ? Theme.accent : nil, detail: running > 0 ? String(running) : nil)
                .help(running > 0 ? "\(running) en cours" : "")
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .padding(.top, 44)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand(perform: move)
        .background { Theme.window.gesture(WindowDragGesture()) }
    }

    @ViewBuilder private func groups(of snapshot: ClusterSnapshot) -> some View {
        NavigationGroup(title: "Machines", isOpen: $showsMachines) {
            ForEach(snapshot.machines, content: row)
            if hasDraft { row(session.workshop.draft, isShown: true) }
            ForEach(session.workshop.aside) { row($0, isShown: false) }
        } accessory: {
            GroupAddButton(title: "Nouvelle machine (⌘N)") { navigator.openNewMachine() }
        }
        NavigationGroup(title: "Stockages", isOpen: $showsStorages) {
            ForEach(snapshot.storages) { storage in
                row(.storage(storage.id), snapshot.title(of: storage), "internaldrive", detail: storage.usage.map { Amount.percent($0.fraction) } ?? session.silence(of: storage).text)
            }
        } accessory: {
            if let addStorage { GroupAddButton(title: "Ajouter un stockage") { addStorage() } }
        }
        NavigationGroup(title: "Serveur", isOpen: $showsHost) {
            ForEach(HostSection.allCases, id: \.self) { row(.host($0), $0.title, $0.symbol) }
        }
    }

    /// Something that has a page, and no sections.
    private func row(_ subject: Place.Subject, _ title: String, _ symbol: String, tint: Color? = nil, detail: String? = nil) -> some View {
        NavigationRow(title: title, symbol: symbol, tint: tint, detail: detail, isSelected: navigator.place.subject == subject) { choose(subject) }
            .id(subject)
    }

    private func row(_ machine: Machine) -> some View {
        opening(.machine(machine.id), machine, tint: session.tint(of: machine), detail: String(machine.id), file: files.file(of: machine.id, on: session.id))
    }

    /// The machines that are being prepared come after those that are there. One at a time has the page.
    private func row(_ draft: NewMachine, isShown: Bool) -> some View {
        Group {
            if isShown { opening(.newMachine, draft.machine, tint: nil, detail: nil, file: draft.file) } else {
                NavigationRow(title: draft.machine.name, symbol: draft.machine.symbol, isSelected: false) {
                    session.workshop.bringForward(draft)
                    choose(.newMachine, .summary)
                }
            }
        }
        .contextMenu {
            Button("Abandonner") {
                session.workshop.drop(draft)
                if isShown, navigator.place.subject == .newMachine { navigator.open(.server) }
            }
        }
    }

    private func opening(_ subject: Place.Subject, _ machine: Machine, tint: Color?, detail: String?, file: MachineFile) -> some View {
        let isOpen = navigator.place.subject == subject
        return NavigationRow(
            title: machine.name, symbol: machine.symbol, tint: tint, detail: detail, isMarked: !isOpen && !file.isPlan && !file.edited.isEmpty,
            isOpen: isOpen, isSelected: false
        ) { choose(subject, isOpen ? .summary : nil) }
            // One that is being made has no sections yet.
            .opened(isOpen) {
                if session.workshop.making(of: machine.id) == nil || subject == .newMachine { MachineSections(subject: subject, kind: machine.kind, file: file) { choose(subject, $0) } }
            }
            .id(subject)
    }

    /// As long as it is on show, or holds something that somebody has typed.
    private var hasDraft: Bool { navigator.place.subject == .newMachine || session.workshop.draft.isWorthKeeping }

    private func choose(_ subject: Place.Subject, _ tab: MachineTab? = nil) {
        navigator.open(subject, tab: tab)
        // So that the arrows go on from here.
        isFocused = true
    }

    private func move(_ direction: MoveCommandDirection) {
        let step = switch direction {
        case .up: -1
        case .down: 1
        default: 0
        }
        let stops = Stop.all(
            in: session.snapshot, open: navigator.place.subject, hasDraft: hasDraft, showsMachines: showsMachines, showsStorages: showsStorages, showsHost: showsHost
        )
        guard step != 0, let index = stops.firstIndex(of: Stop(navigator)), stops.indices.contains(index + step) else { return }
        // From one machine to the next, the section stays the same: they can be compared.
        navigator.open(stops[index + step].subject, tab: stops[index + step].tab)
    }

    private struct Arrival: Hashable {
        let stop: Stop
        let hasRows: Bool
    }

    /// Brings what is on show into view, a machine with all its sections. The search may lead to something further down, or in a group that is folded.
    private func reveal() {
        withAnimation(Motion.layout) {
            switch navigator.place.subject {
            case .machine, .newMachine: showsMachines = true
            case .storage: showsStorages = true
            case .host: showsHost = true
            case .server, .tasks: break
            }
            position.scrollTo(id: navigator.place.subject)
        }
    }
}

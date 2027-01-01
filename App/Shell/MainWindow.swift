import ProxmoxKit
import SwiftUI

/// What there is on the left, the page about one of them on the right.
struct MainWindow: View {
    let library: ServerLibrary
    let consoles: Consoles
    let files: MachineFiles
    @State private var navigator: Navigator
    @State private var spotlight = Spotlight()

    init(library: ServerLibrary, consoles: Consoles, files: MachineFiles) {
        (self.library, self.consoles, self.files) = (library, consoles, files)
        _navigator = State(initialValue: Navigator(server: library.ids.first ?? ""))
    }

    /// On servers that are there already, for a picture or a trial.
    init(sessions: [ServerSession]) { self.init(library: .keepingNothing(sessions), consoles: Consoles(), files: MachineFiles()) }

    private var sessions: [ServerSession] { library.sessions }

    var body: some View {
        HStack(spacing: 0) {
            if library.isAtDoor {
                ConnectionPage(library: library).transition(.opacity)
            } else if let server = library[navigator.place.server], server.session == nil {
                VStack(spacing: 0) {
                    ServerSwitcher(current: server.id) { navigator.open(Place(server: $0, subject: .server)) }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 44)
                .frame(width: 244)
                .background { Theme.window.gesture(WindowDragGesture()) }
                ClosedServerPage(server: server, library: library).modifier(Pane())
            } else if let session = sessions.first(where: { $0.id == navigator.place.server }) {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Sidebar(session: session)
                        // A copy is only there to look around: from anywhere in it, this leads to the server itself.
                        if session.link.recordedAt != nil {
                            Button("Se connecter à mon serveur") { library.connect() }
                                .buttonStyle(WideButtonStyle(isPrimary: true))
                                .padding(.horizontal, 10)
                                .padding(.bottom, 8)
                        }
                    }
                    .frame(width: 244)
                    page(of: session)
                        .onChange(of: session.snapshot?.machines.map(\.id)) { _, machines in
                            if let machines { files.forget(allBut: machines, on: session.id) }
                        }
                        .modifier(Pane())
                }
                .modifier(StorageSetup(session: session))
                .holdsRootGate(of: session)
            }
        }
        .animation(Motion.layout, value: library.isAtDoor)
        .overlay {
            if navigator.isSearching, !library.isAtDoor, let session = sessions.first(where: { $0.id == navigator.place.server }) {
                SearchPalette(sessions: sessions, session: session) { navigator.isSearching = false }
            }
        }
        .modifier(ServerUpkeep(library: library))
        .environment(navigator)
        .environment(consoles)
        .environment(\.connectServer, ConnectServerAction { library.connect() })
        .environment(files)
        .environment(spotlight)
        // For the menus.
        .focusedSceneValue(navigator)
        .background(Theme.window)
        .ignoresSafeArea()
        .frame(minWidth: 1080, minHeight: 640)
    }

    @ViewBuilder private func page(of session: ServerSession) -> some View {
        if let snapshot = session.snapshot {
            switch resolved(in: snapshot, of: session) {
            case .server: ServerPage(session: session, snapshot: snapshot)
            case .making(let making): MakingPage(session: session, making: making)
            case .machine(let machine): MachinePage(session: session, snapshot: snapshot, machine: machine, file: files.file(of: machine.id, on: session.id))
            case .newMachine: NewMachinePage(session: session, snapshot: snapshot, draft: session.workshop.draft)
            case .storage(let storage): StoragePage(session: session, snapshot: snapshot, storage: storage)
            case .host(let section): HostPage(session: session, snapshot: snapshot, section: section)
            case .tasks: TasksPage(session: session, opened: navigator.task)
            }
        } else {
            SilentServerPage(session: session, failure: session.failure, library: library)
        }
    }

    /// The page, detached from the edges of the window.
    private struct Pane: ViewModifier {
        func body(content: Content) -> some View {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
                .clipShape(.rect(cornerRadius: Radius.tile))
                .padding([.vertical, .trailing], 8)
        }
    }

    private enum Resolved {
        case server
        case machine(Machine)
        case making(Making)
        case newMachine
        case storage(Storage)
        case host(HostSection)
        case tasks
    }

    /// Something that has just been deleted leaves the server in its place.
    private func resolved(in snapshot: ClusterSnapshot, of session: ServerSession) -> Resolved {
        switch navigator.place.subject {
        case .server: .server
        case .machine(let id): session.workshop.making(of: id).map(Resolved.making) ?? snapshot.machine(id).map(Resolved.machine) ?? .server
        case .newMachine: .newMachine
        case .storage(let id): snapshot.storages.first { $0.id == id }.map(Resolved.storage) ?? .server
        case .host(let section): .host(section)
        case .tasks: .tasks
        }
    }
}

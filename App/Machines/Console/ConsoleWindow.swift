import AppKit
import ProxmoxKit
import SwiftUI

/// The consoles that have left their page, each in a window that can fill the screen. One for each machine.
struct ConsoleWindows: Scene {
    let sessions: [ServerSession]
    let consoles: Consoles

    nonisolated static let id = "console"

    var body: some Scene {
        WindowGroup("Console", id: Self.id, for: Consoles.Place.self) { place in
            if let place = place.wrappedValue, let session = sessions.first(where: { $0.id == place.server }) {
                if let machine = session.snapshot?.machine(place.machine) {
                    ConsoleWindow(session: session, machine: machine, console: consoles.console(at: place))
                } else if session.snapshot != nil {
                    WindowCloser()
                }
            } else {
                WindowCloser()
            }
        }
        .windowToolbarStyle(.unifiedCompact(showsTitle: true))
        .defaultSize(width: 980, height: 660)
        // It would call machines nobody has asked for.
        .restorationBehavior(.disabled)
        // « New window » would open one about nothing.
        .commandsRemoved()
        .onChange(of: sessions.map(\.id)) { consoles.forget(allBut: sessions.map(\.id)) }
    }
}

/// In place of a machine that is gone, or whose server is.
private struct WindowCloser: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View { Color.clear.onAppear { dismiss() } }
}

/// A console and nothing else, from edge to edge. Its tools are in the bar of the window, which goes away in full screen until the pointer comes.
struct ConsoleWindow: View {
    let session: ServerSession
    let machine: Machine
    let console: MachineConsole

    @State private var setup: Reading<MachineSetup> = .pending
    @State private var isWide = true
    @State private var frame = WindowFrame()

    private struct Version: Hashable {
        let endedJobs: Int?
        let isOn: Bool
    }

    var body: some View {
        let desk = ConsoleDesk(session: session, machine: machine, console: console, offer: offer)
        // What leads away from the console leads to another window: none of it is offered here.
        ConsoleScreen(desk: desk, hasKeyboard: .constant(true)) { $0 == .readAgain ? .act { Task { await read() } } : nil }
            .frame(minWidth: 520, minHeight: 320)
            .onGeometryChange(for: Bool.self) { $0.size.width > 900 } action: { isWide = $0 }
            .navigationTitle(machine.name)
            .navigationSubtitle(desk.remark ?? "")
            .toolbar {
                if desk.hasChoice {
                    ToolbarItem(placement: .principal) { ConsoleChoice(desk: desk) }
                        .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 4) {
                        if desk.standing == .live, let call = desk.call { ConsoleTools(face: call.face, place: desk.place, areNamed: isWide) }
                        IconButton(
                            symbol: frame.isFull ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                            title: frame.isFull ? "Quitter le plein écran" : "Plein écran", isFilled: false
                        ) { frame.window?.toggleFullScreen(nil) }
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // One surface, bar included, dark in both themes.
            .background { TerminalLook.color(TerminalLook.background).ignoresSafeArea() }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .preferredColorScheme(.dark)
            .windowToolbarFullScreenVisibility(.onHover)
            .background { WindowFinder(frame: frame) }
            .task(id: Version(endedJobs: session.endedJobs[machine.id], isOn: machine.load != nil)) { await read() }
            .onAppear { console.isInWindow = true }
            .onDisappear { console.isInWindow = false }
    }

    /// What the machine lacks is given to it from its page.
    private var offer: Reading<ConsoleOffer> {
        let offer = ConsoleOffer.reading(of: machine, from: setup) { Inventory(running: $0.current, stored: $0.next, wanted: $0.next) }
        return if case .ready(let all) = offer { .ready(all.onlyOpen) } else { offer }
    }

    private func read() async {
        do { setup = .ready(try await session.link.setup(of: machine)) } catch .cancelled { return } catch { setup = .failed(error.explanation) }
    }
}

/// The window around a view, and whether it fills the screen.
@Observable
private final class WindowFrame {
    @ObservationIgnored weak var window: NSWindow?
    var isFull = false
}

private struct WindowFinder: NSViewRepresentable {
    let frame: WindowFrame

    func makeNSView(context: Context) -> Finder { Finder(frame: frame) }
    func updateNSView(_ view: Finder, context: Context) {}

    final class Finder: NSView {
        private let found: WindowFrame

        init(frame: WindowFrame) {
            found = frame
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("only made in code") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            found.window = window
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            NotificationCenter.default.addObserver(self, selector: #selector(fullScreenChanged), name: NSWindow.didEnterFullScreenNotification, object: window)
            NotificationCenter.default.addObserver(self, selector: #selector(fullScreenChanged), name: NSWindow.didExitFullScreenNotification, object: window)
        }

        @objc private func fullScreenChanged() { found.isFull = window?.styleMask.contains(.fullScreen) == true }
    }
}

import ProxmoxKit
import SwiftUI

/// The machine itself: its text console, and its screen when it has one.
struct ConsolePage: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    /// Why Proxmox has turned down what was asked from here.
    @State private var refusal: String?
    @Environment(Consoles.self) private var consoles
    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight
    @Environment(\.connectServer) private var connectServer
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        let console = consoles.console(at: place)
        VStack(spacing: Spacing.block) {
            if let refusal { RefusalNotice(reason: refusal) { self.refusal = nil } }
            if console.isInWindow {
                ConsoleFrame { EmptyView() } screen: { ConsoleNoticeView(notice: .elsewhere, deed: errand) }
            } else {
                let offer = ConsoleOffer.reading(of: machine, from: file.setup) { _ in file.inventory }
                ConsoleBoard(desk: ConsoleDesk(session: session, machine: machine, console: console, offer: offer), openWindow: showWindow, errand: errand) {
                    // A virtual machine asks by itself, and Proxmox has nothing to say about it.
                    if machine.kind == .container, file.setup.value != nil { login }
                }
            }
        }
        .id(place)
        .padding(.horizontal, Spacing.page)
        .padding(.bottom, isBarShown ? 80 : 8)
        .animation(Motion.layout, value: isBarShown)
        .animation(Motion.layout, value: refusal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: place) { refusal = nil }
    }

    /// `ChangesBar` floats over the bottom of the page. Other pages scroll from under it, and the last line of a terminal is the one that matters.
    private var isBarShown: Bool { ChangesBar.isShown(for: file, on: machine) }

    private var place: Consoles.Place { Consoles.Place(server: session.id, machine: machine.id) }

    /// The way around the login of a container.
    @ViewBuilder private var login: some View {
        switch ConsoleLogin(file.inventory) {
        case .asked:
            DeedButton(deed: giving(
                .consoleMode, ConsoleMode.shell.rawValue, asking: "Entrer dans \(machine.name) sans identifiants\u{00A0}?",
                "La console s’ouvrira directement en root. Tous ceux qui ont le droit de l’ouvrir auront donc tous les pouvoirs dans ce conteneur. "
                    + "Il doit redémarrer pour que ça change."
            )) {
                Label("Entrer sans identifiants", systemImage: "key")
            }
            .buttonStyle(.secondary)
            .disabled(file.isApplying)
        case .askedUntilNextStart:
            HStack(spacing: 7) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.warning)
                Text("Sans identifiants au prochain démarrage").font(.text).foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
        case .skipped: EmptyView()
        }
    }

    private func errand(for step: ConsoleNotice.Step) -> ConsoleDeed? {
        switch step {
        case .connectServer: connectServer.map { connect in .act { connect() } }
        case .readAgain: .act { Task { await file.load(machine, from: session) } }
        case .addSerialPort:
            giving(
                .serialPort(of: file.configuration.freeSlot(of: "serial", below: 4) ?? "serial0"), "socket", asking: "Ajouter un port série à \(machine.name)\u{00A0}?",
                "Elle doit redémarrer pour l’avoir."
            )
        case .giveScreen:
            giving(
                .display, VirtualDisplay.standard.text, asking: "Ajouter un écran à \(machine.name)\u{00A0}?",
                "Son réglage Affichage, dans Matériel, devient VGA standard. Elle doit redémarrer pour l’avoir."
            )
        case .showCard(let slot): .act { navigator.show(Setting.pciDevice(of: slot).id, of: machine.id, on: .hardware, under: spotlight) }
        case .showAccess: .act { navigator.open(.machine(machine.id), tab: .access) }
        case .showWindow: .act(showWindow)
        case .leaveWindow: .act { dismissWindow(id: ConsoleWindows.id, value: place) }
        default: nil
        }
    }

    /// Something the machine only takes at its next start. One that is off has it when it starts: there is nothing to ask.
    private func giving(_ setting: Setting<String>, _ value: String, asking title: String, _ consequence: String) -> ConsoleDeed {
        guard machine.load != nil else { return .act { give(setting, value, restartsNow: false) } }
        return .ask(ConsoleQuestion(title: title, consequence: consequence) { give(setting, value, restartsNow: $0) })
    }

    private func give(_ setting: Setting<String>, _ value: String, restartsNow: Bool) {
        Task {
            refusal = await file.set(setting, to: value, of: machine, in: session) ? nil : file.refusal
            if refusal == nil, restartsNow { await session.launch(.power(.reboot), on: machine) }
        }
    }

    private func showWindow() { openWindow(id: ConsoleWindows.id, value: place) }
}

/// Opens what connects a real server.
struct ConnectServerAction {
    private let open: () -> Void

    init(_ open: @escaping () -> Void) { self.open = open }

    func callAsFunction() { open() }
}

extension EnvironmentValues {
    /// `nil` where nothing can connect a server: nobody is then invited to.
    @Entry var connectServer: ConnectServerAction?
}

import ProxmoxKit
import RemoteScreenKit
import SwiftUI
import TerminalKit

/// The console of a machine as it is now, and what can be done about it, whether it shows on a page or in a window.
struct ConsoleDesk {
    let session: ServerSession
    let machine: Machine
    let console: MachineConsole
    let offer: Reading<ConsoleOffer>

    /// To the one on show.
    var way: Reading<ConsoleOffer.Way> {
        switch offer {
        case .pending: .pending
        case .failed(let reason): .failed(reason)
        case .ready(let offer): .ready(offer.way(console.choice))
        }
    }

    var call: ConsoleCall? { way.value.flatMap { console.calls[$0.kind] } }

    /// Whether there is more than one to choose from.
    var hasChoice: Bool { (offer.value?.ways.count ?? 0) > 1 }

    /// What the program in the terminal calls itself, `aris@home-lab: ~`, or how to get the pointer back from a machine that keeps it.
    var remark: String? {
        guard standing == .live else { return nil }
        return switch call?.face {
        case .terminal(let terminal, _)?: terminal.title.isEmpty ? nil : terminal.title
        case .screen(let screen)?: screen.holdsPointer ? "⌃⌥ rend le pointeur au Mac" : nil
        case nil: nil
        }
    }

    var place: Consoles.Place { Consoles.Place(server: session.id, machine: machine.id) }

    var job: MachineJob? {
        session.jobs[machine.id].flatMap { $0.isRunning ? $0.action : nil }
    }

    var standing: ConsoleStanding {
        ConsoleStanding(of: machine, doing: job, isCopy: session.link.recordedAt != nil, way: way, stage: call?.stage)
    }

    var notice: ConsoleNotice? {
        if standing == .live, case .terminal(_, let silence)? = call?.face, let notice = ConsoleNotice(silence.depth, of: machine) { return notice }
        return ConsoleNotice(standing, of: machine, status: session.status(of: machine).text)
    }

    /// The one to call by itself, as soon as somebody looks at it.
    var isCallMissing: Bool { standing == .connecting && call == nil }

    func dial() {
        guard session.link.recordedAt == nil, let way = way.value, way.gap == nil else { return }
        let call = ConsoleCall(way.kind, to: machine, over: session.link)
        if case .screen(let screen) = call.face { screen.mayHoldPointer = offer.value?.hasRelativePointer == true }
        console.start(call, on: machine.id, of: session)
    }

    /// `nil` for a step that leads away from the console.
    func deed(for step: ConsoleNotice.Step) -> ConsoleDeed? {
        switch step {
        case .wake(let command): .act { if case .launch(let job, _) = command.course(for: machine) { launch(job) } }
        case .restart: .ask(ConsoleQuestion(title: "Redémarrer \(machine.name)\u{00A0}?", answers: [.init(title: step.title) { launch(.power(.reboot)) }]))
        case .reconnect, .retry: .act(dial)
        case .pressReturn: .act { if case .terminal(let terminal, _)? = call?.face { terminal.onInput?(Data("\r".utf8)) } }
        default: nil
        }
    }

    private func launch(_ job: MachineJob) {
        Task { await session.launch(job, on: machine) }
    }
}

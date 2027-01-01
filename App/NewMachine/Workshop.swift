import Foundation
import Observation
import ProxmoxKit

/// The machines of a server that are not there yet: those being prepared, and those being made.
@Observable
final class Workshop {
    /// The one on the page of a new machine.
    private(set) var draft = NewMachine()
    /// Others that hold something, while that one is on the page.
    private(set) var aside: [NewMachine] = []
    /// In the order in which they were asked for.
    private(set) var makings: [Making] = []
    @ObservationIgnored let fetches = SystemFetches()

    func making(of number: Machine.ID) -> Making? { makings.first { $0.number == number } }

    // Making

    /// Makes the machine that was prepared: its system is fetched first when the server does not have it. The window follows.
    func makeDraft(in session: ServerSession, followedBy navigator: Navigator) {
        let prepared = draft
        guard let order = prepared.order(beside: session.snapshot?.machines ?? []) else { return }
        draft = NewMachine()
        make(OrderRecipe(order, limits: prepared.machine.limits, from: prepared.source), comingFrom: .draft(prepared), in: session, followedBy: navigator)
    }

    /// Has a machine made, and takes the window to it at once.
    func make(_ recipe: any MachineRecipe, comingFrom origin: Making.Origin, in session: ServerSession, followedBy navigator: Navigator) {
        let making = Making(recipe, from: origin, escort: Escort(navigator: navigator, server: session.id))
        makings.append(making)
        navigator.open(.machine(making.number))
        proceed(with: making, in: session)
    }

    /// Goes on where it stopped: what is there already is not fetched again.
    func proceed(with making: Making, in session: ServerSession) {
        making.work = Task {
            if await making.proceed(in: session) { await finish(making, in: session) } else if making.stage == .stopping { giveUp(making) }
        }
    }

    /// The machine is there: from now on it is one like any other.
    private func finish(_ making: Making, in session: ServerSession) async {
        makings.removeAll { $0 === making }
        let (machine, startsAfter) = (making.machine.held(by: nil), making.recipe.startsAfter)
        making.escort.lead(from: machine.id, to: .machine(machine.id), tab: startsAfter ? .console : .summary)
        await session.welcome(machine, startedAfter: startsAfter ? making.tasks.last : nil)
    }

    /// Ends what is under way. What was filled in comes back once nothing is left of the machine.
    func stop(_ making: Making, in session: ServerSession) {
        guard case .working(.fetch, let task) = making.stage else {
            Task { await making.interrupt(over: session.link) }
            return
        }
        making.work?.cancel()
        giveUp(making)
        if let task { Task { await letGo(of: task, in: session) } }
    }

    /// Another machine may still be waiting for the same system.
    func letGo(of download: TaskID, in session: ServerSession) async {
        if !makings.contains(where: { $0.stage == .working(.fetch, download) }) { await fetches.release(download, over: session.link) }
    }

    /// Goes back to where it was asked for.
    func giveUp(_ making: Making) {
        makings.removeAll { $0 === making }
        switch making.origin {
        case .machine(let id, let tab): making.escort.lead(from: making.number, to: .machine(id), tab: tab)
        case .storage(let id): making.escort.lead(from: making.number, to: .storage(id))
        case .draft(let draft):
            // Somebody who has gone elsewhere may be filling in another one.
            guard making.escort.isAt(making.number) else { return aside.append(draft) }
            bringForward(draft)
            making.escort.lead(from: making.number, to: .newMachine, tab: .summary)
        }
    }

    /// A machine that is not on the server yet leaves its number to the one that has taken it there.
    ///
    /// - Parameter moment: when that list was asked for. What was being made until then may still be in it.
    func makeWay(for listed: ClusterSnapshot, askedAt moment: Date, beside machines: [Machine]) {
        for making in makings where making.isOnlyPlanned && making.since < moment {
            if let other = listed.machine(making.number) { making.makeWay(for: other, beside: machines) }
        }
    }

    // Preparing

    /// Starts another one from a system that is there. What was being prepared is set aside.
    func prepare(from system: Volume, on node: Node.ID) {
        if draft.isWorthKeeping { aside.append(draft) }
        draft = NewMachine()
        draft.change(to: system.kind == .containerTemplate ? .container : .virtualMachine)
        draft.node = node
        // Its page proposes the options that go with it.
        draft.begin(with: .stored(system.id), proposing: Configuration())
    }

    /// Puts one that was set aside on the page.
    func bringForward(_ other: NewMachine) {
        aside.removeAll { $0 === other }
        if draft.isWorthKeeping { aside.append(draft) }
        draft = other
    }

    func drop(_ other: NewMachine) {
        if other === draft { draft = NewMachine() } else { aside.removeAll { $0 === other } }
    }
}

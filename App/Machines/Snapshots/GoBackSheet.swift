import ProxmoxKit
import SwiftUI

/// Puts a machine back as it was in a snapshot, once it is clear what goes away.
struct GoBackSheet: View {
    let session: ServerSession
    let machine: Machine
    let target: Snapshot
    /// The last snapshot on the way to the present: what has changed since then is nowhere else.
    let lastKept: Snapshot?

    @State private var startsAfter: Bool

    init(session: ServerSession, machine: Machine, target: Snapshot, lastKept: Snapshot?) {
        (self.session, self.machine, self.target, self.lastKept) = (session, machine, target, lastKept)
        _startsAfter = State(initialValue: machine.load != nil)
    }

    var body: some View {
        SheetFrame(title: "Revenir à \(target.id)", symbol: "arrow.uturn.backward", confirmation: "Revenir à cet état", isDangerous: true) {
            Task { await session.launch(.restoreSnapshot(target.id), on: machine, thenStarts: startsAfter && !target.holdsMemory) }
        } content: {
            BeforeAfter(
                machineSymbol: machine.symbol,
                losses: [lastKept.map { "\($0.takenAt.age) de changements perdus" } ?? "Tout ce qu’elle contient est perdu"],
                remainder: lastKept.flatMap { $0.id == target.id ? nil : "Le reste est dans \($0.id)" },
                after: .init(
                    symbol: "camera", title: target.id,
                    facts: [target.takenAt.precise]
                        + (target.holdsMemory ? ["Disques, réglages et mémoire", "Reprend là où elle en était"] : ["Disques et réglages"])
                )
            )
            // With its memory, it goes on by itself.
            if !target.holdsMemory {
                AnswerRow(title: "Démarrer ensuite", symbol: "play") { Switch(title: "Démarrer ensuite", isOn: $startsAfter) }
            }
        }
    }
}

extension ServerSession {
    /// For a job that leaves the machine off.
    func launch(_ job: MachineJob, on machine: Machine, thenStarts: Bool) async {
        await launch(job, on: machine)
        if thenStarts, jobs[machine.id]?.failure == nil { await launch(.power(.start), on: machine) }
    }
}

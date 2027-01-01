import ProxmoxKit
import SwiftUI

/// Which machine this is, how it is, and what can be done to it as a whole.
struct MachineHeader: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine

    var body: some View {
        PageHeader(title: machine.name, state: session.status(of: machine), facts: facts) {
            MachineTile(session: session, machine: machine, side: 42)
        } commands: {
            MachineCommands(session: session, snapshot: snapshot, machine: machine)
        }
    }

    private var facts: [String] {
        [machine.reference, session.addresses[machine.id]?.first, machine.load.map { "Démarrée il y a \($0.uptime.coarse)" }].compactMap(\.self) + machine.tags
    }
}

/// A machine in one symbol: what kind it is, and by its colour whether it is on.
struct MachineTile: View {
    let session: ServerSession
    let machine: Machine
    var side = 32.0

    var body: some View {
        IconTile(symbol: machine.symbol, tint: session.tint(of: machine), side: side)
            .animation(Motion.state, value: machine.state)
    }
}

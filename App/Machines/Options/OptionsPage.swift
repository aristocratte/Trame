import ProxmoxKit
import SwiftUI

/// How the machine behaves, apart from what it is made of.
struct OptionsPage: View, OptionHolder {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    /// Files of the host that a machine can be told to use.
    @State private var snippets: [Volume.ID] = []

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        let holders: [any OptionHolder.Type] = [
            StartupBlock.self, SystemBlock.self, CloudInitBlock.self, ContainerSystemBlock.self, ContainerRightsBlock.self, ContainerConsoleBlock.self, BehaviourBlock.self,
        ]
        return holders.flatMap { $0.entries(for: kind) }
    }

    var body: some View {
        ReadingView(reading: file.setup) { _ in
            StartupBlock(kind: machine.kind, file: file)
            switch machine.kind {
            case .virtualMachine:
                SystemBlock(session: session, file: file)
                CloudInitBlock(session: session, machine: machine, file: file, snippets: snippets)
            case .container:
                ContainerSystemBlock(machine: machine, file: file)
                ContainerRightsBlock(file: file)
                ContainerConsoleBlock(file: file)
            }
            BehaviourBlock(session: session, machine: machine, file: file, snippets: snippets)
        }
        // What is half typed belongs to one machine.
        .id(machine.id)
        .task(id: machine.id) { snippets = await session.snippets(for: machine) }
    }
}

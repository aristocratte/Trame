import ProxmoxKit
import SwiftUI

/// What can be asked of the machine on show: in words what is asked every day, in a menu everything else.
struct MachineCommands: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine

    @Environment(MachineFile.self) private var file
    /// The shutdown that has lasted for longer than it should.
    @State private var hanging: UUID?
    @State private var asked: MachineCommand?

    var body: some View {
        let target = CommandTarget(session: session, snapshot: snapshot, machine: machine, file: file)
        let situation = target.situation
        let job = session.jobs[machine.id]
        let shutdown = situation.isShuttingDown ? job?.id : nil
        let main: [MachineCommand] = if shutdown != nil, shutdown == hanging {
            [.stop]
        } else if job?.isRunning == false, job?.action.isShutdown == true, machine.load != nil {
            // It has had all the time it was given.
            [.shutdown, .stop]
        } else {
            situation.main
        }
        HStack(spacing: 8) {
            ForEach(main) { command in
                CommandButton(command: command, target: target)
                    .disabled(!situation.allows(command))
                    .transition(.opacity)
            }
            if !situation.others.isEmpty {
                IconMenu(title: "Autres actions") {
                    ForEach(situation.others, id: \.self) { family in
                        Section {
                            ForEach(family) { command in
                                Button { asked = command } label: {
                                    // macOS 27 leaves the symbols of a menu out unless it is told.
                                    Label(command.menuTitle, systemImage: command.symbol).labelStyle(.titleAndIcon)
                                }
                                .keyboardShortcut(command.shortcut)
                                .disabled(!situation.allows(command))
                            }
                        }
                    }
                }
                .carries(out: $asked, on: target)
                .background {
                    // A menu only listens to the keyboard once it is open.
                    ForEach(situation.others.flatMap(\.self).filter { $0.shortcut != nil && situation.allows($0) }) { command in
                        Button(command.title) { asked = command }.keyboardShortcut(command.shortcut).hidden()
                    }
                }
            }
        }
        .animation(Motion.state, value: main)
        .focusedSceneValue(\.machineMenu, MachineMenu(families: [situation.main] + situation.others, allows: situation.allows) { asked = $0 })
        .task(id: shutdown) {
            guard let shutdown else { return }
            // Most systems take less.
            try? await Task.sleep(for: .seconds(12))
            if !Task.isCancelled { hanging = shutdown }
        }
    }
}

private struct CommandButton: View {
    let command: MachineCommand
    let target: CommandTarget
    @State private var asked: MachineCommand?

    var body: some View {
        Button { asked = command } label: { Label(command.title, systemImage: command.symbol) }
            .buttonStyle(ActionButtonStyle(kind: isTheOneToPress ? .primary : .secondary))
            .keyboardShortcut(command.shortcut)
            .carries(out: $asked, on: target)
    }

    private var isTheOneToPress: Bool {
        switch command {
        case .start, .resume, .clone: true
        default: false
        }
    }
}

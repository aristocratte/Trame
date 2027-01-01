import ProxmoxKit
import SwiftUI

/// Which machine a command is for, with what is known about it.
struct CommandTarget {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    var situation: Situation {
        let job = session.jobs[machine.id]
        return Situation(machine: machine, job: job?.isRunning == true ? job?.action : nil, hasOtherNode: snapshot.nodes.count > 1)
    }

    func obstacles(before command: MachineCommand) -> [Obstacle] {
        Obstacle.before(command, for: machine, set: file.configuration, holding: file.snapshots.value?.count)
    }

    func launch(_ job: MachineJob) {
        Task { await session.launch(job, on: machine) }
    }
}

extension View {
    /// Carries a command out as soon as there is one: at once, after a question, or in a sheet. `done` runs once it is on its way.
    func carries(out command: Binding<MachineCommand?>, on target: CommandTarget, done: @escaping () -> Void = {}) -> some View {
        modifier(CommandRunner(command: command, target: target, done: done))
    }
}

private struct CommandRunner: ViewModifier {
    @Binding var command: MachineCommand?
    let target: CommandTarget
    let done: () -> Void

    @Environment(Navigator.self) private var navigator

    /// Something asked before a job starts.
    private struct Asked: Identifiable {
        let id: MachineCommand
        let question: Course.Question
        let job: MachineJob
    }

    func body(content: Content) -> some View {
        content
            .popover(item: asked, arrowEdge: .bottom) { asked in
                let obstacles = target.obstacles(before: asked.id)
                if !obstacles.isEmpty {
                    ObstacleList(obstacles: obstacles, target: target) { finish {} }
                        .padding(18)
                        .frame(width: 430)
                } else if asked.id == .shutdown {
                    ShutdownQuestion(question: asked.question.text, usualDelay: usualDelay) { terms in
                        finish { target.launch(terms.job) }
                    }
                } else {
                    Confirmation(question: asked.question.text, consequence: asked.question.consequence, confirmation: asked.id.title) {
                        finish { target.launch(asked.job) }
                    }
                }
            }
            .sheet(item: form) { form in
                switch form {
                // What comes out of these two is on a tab of its own.
                case .takeSnapshot: NewSnapshotSheet(session: target.session, machine: target.machine, file: target.file) { follow(on: .snapshots) }
                case .backUp: NewBackupSheet(session: target.session, machine: target.machine, file: target.file) { follow(on: .backups) }
                case .clone: CloneMachineSheet(target: target, done: done)
                case .migrate: MigrateMachineSheet(target: target, done: done)
                case .delete: DeleteMachineSheet(target: target, done: done)
                case .openMonitor: MonitorSheet(session: target.session, machine: target.machine, done: done)
                }
            }
            .onChange(of: command) { _, command in
                if case .launch(let job, nil) = command?.course(for: target.machine) { finish { target.launch(job) } }
            }
    }

    /// In seconds. Proxmox only looks at the startup order of a virtual machine.
    private var usualDelay: Int { target.machine.kind == .virtualMachine ? target.file.configuration[.shutdownDelay] ?? 60 : 60 }

    private func follow(on tab: MachineTab) {
        navigator.open(.machine(target.machine.id), tab: tab)
        done()
    }

    private func finish(_ action: () -> Void) {
        command = nil
        action()
        done()
    }

    private var asked: Binding<Asked?> {
        Binding {
            guard let command, case .launch(let job, let question?) = command.course(for: target.machine) else { return nil }
            return Asked(id: command, question: question, job: job)
        } set: { if $0 == nil { command = nil } }
    }

    private var form: Binding<Course.Form?> {
        Binding {
            guard case .fill(let form) = command?.course(for: target.machine) else { return nil }
            return form
        } set: { if $0 == nil { command = nil } }
    }
}

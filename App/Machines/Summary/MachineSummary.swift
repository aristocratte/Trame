import ProxmoxKit
import SwiftUI

/// How a machine is, at a glance: what it takes, what it is, what it is for and what has been done to it.
struct MachineSummary: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    @State private var choice = HistoryChoice()
    @State private var feed = UsageFeed()
    @State private var inside = Inside.unknown

    private struct Subject: Hashable {
        let machine: Machine.ID
        let isOn: Bool
        let span: HistorySpan
    }

    var body: some View {
        let now = session.link.recordedAt ?? .now
        VStack(alignment: .leading, spacing: Spacing.block) {
            KeyFigures(machine: machine, lastHour: feed.lastHour, now: now, selection: $choice.metric)
            SummaryColumns(isLevel: true) {
                HistoryBlock(
                    metric: choice.metric, trace: feed.trace, silence: machine.silence, isLive: machine.isMeasured,
                    isRecorded: session.link.recordedAt != nil, span: $choice.span
                )
                PropertiesBlock(session: session, machine: machine, file: file, inside: inside)
            }
            SummaryColumns {
                VStack(spacing: Spacing.block) {
                    if let report = inside.report { FileSystemsBlock(report: report) }
                    LatestTasksBlock(tasks: tasks)
                }
                // Why they cannot be read is said above.
                if !file.setup.hasFailed {
                    NotesBlock(snapshot: snapshot, machine: machine, file: file)
                        // What is being typed about one machine does not follow to the next.
                        .id(machine.id)
                }
            }
        }
        .task(id: Subject(machine: machine.id, isOn: machine.load != nil, span: choice.span)) {
            await feed.follow(UsageSource(machine, from: session.link), over: choice.span)
        }
        .task(id: Question(machine: machine.id, hasSomebody: hasSomebody)) {
            inside = .unknown
            guard hasSomebody else { return }
            await Inside.watch(machine, by: session.link.parts.machines) { found in withAnimation(Motion.layout) { inside = found } }
        }
    }

    private struct Question: Hashable {
        let machine: Machine.ID
        let hasSomebody: Bool
    }

    /// Whether anybody can say what is inside. For a virtual machine, only its agent.
    private var hasSomebody: Bool {
        guard case .running = machine.state else { return false }
        return machine.kind == .container || file.setup.value?.current[.usesGuestAgent] == true
    }

    /// The machine's own list is only read again once a job has ended. What the server says all the time shows it from its start.
    private var tasks: Reading<[TaskRecord]> {
        guard case .ready(let known) = file.tasks else { return file.tasks }
        return .ready(known.updated(with: session.tasks.filter { $0.subject == String(machine.id) }))
    }
}

extension Reading {
    fileprivate var hasFailed: Bool {
        if case .failed = self { true } else { false }
    }
}

import ProxmoxKit
import SwiftUI

/// Tasks on the left, the log of the chosen one on the right.
struct TaskBrowser: View {
    let session: ServerSession
    /// Newest first.
    let tasks: [TaskRecord]
    /// The one somebody came for.
    let opened: TaskID?
    /// Not on the page of a machine, where it is always the same.
    let namesMachines: Bool

    @State private var visit: Visit

    init(session: ServerSession, tasks: [TaskRecord], opened: TaskID?, namesMachines: Bool = false) {
        (self.session, self.tasks, self.opened, self.namesMachines) = (session, tasks, opened, namesMachines)
        _visit = State(initialValue: Visit(for: opened))
    }

    var body: some View {
        Group {
            if tasks.isEmpty {
                EmptyLine(symbol: "list.bullet", text: "Aucune tâche")
                    .background(Theme.block, in: .rect(cornerRadius: Radius.block))
            } else {
                let shown = tasks.filter(visit.filter.accepts)
                let current = shown.first { $0.id == visit.chosen } ?? shown.first
                TwoPanes(spacing: Spacing.block) {
                    TaskList(tasks: tasks, shown: shown, subject: subject, selection: current?.id, filter: $visit.filter) { visit.chosen = $0 }
                        // It starts again at the one asked for.
                        .id(visit.asked)
                    if let current {
                        TaskLogBlock(session: session, task: current, machine: namesMachines ? machine(of: current) : nil).id(current.id)
                    } else {
                        Color.clear
                    }
                }
            }
        }
        // What is on show stays when nobody asks for anything any more.
        .onChange(of: opened) { _, task in if let task { visit = Visit(for: task) } }
    }

    private func machine(of task: TaskRecord) -> Machine? {
        task.machine.flatMap { session.snapshot?.machine($0) }
    }

    private func subject(of task: TaskRecord) -> TaskRow.Subject? {
        guard namesMachines else { return nil }
        if let machine = machine(of: task) { return .machine(name: machine.name) }
        return (task.machine.map { "machine \($0), supprimée" } ?? task.subject).map(TaskRow.Subject.other)
    }
}

/// What somebody looks at, from the moment they come for a task until they come for another.
private struct Visit {
    let asked: TaskID?
    /// The latest one shows without it, or when it is not in the list.
    var chosen: TaskID?
    var filter = TaskFilter()

    init(for task: TaskID?) { (asked, chosen) = (task, task) }
}

/// A list, and what is said of the one chosen in it. Each as tall as what it holds, as far as there is room.
///
/// The list goes down at least as far as its neighbour. The other way round, a log of one line would sit in an empty well.
private struct TwoPanes: Layout {
    let spacing: Double

    private func sizes(of subviews: Subviews, in room: CGSize) -> [CGSize] {
        // A line of a backup's log is 82 characters long, and fits in the window as it opens.
        let list = min(420, max(340, room.width * 0.35))
        let widths = [list, max(0, room.width - list - spacing)]
        var heights = zip(subviews, widths).map { min(room.height, $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height) }
        heights[0] = max(heights[0], heights[1])
        return zip(widths, heights).map { CGSize(width: $0, height: $1) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 1000
        return CGSize(width: width, height: sizes(of: subviews, in: CGSize(width: width, height: proposal.height ?? .infinity))[0].height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes(of: subviews, in: bounds.size)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(size))
            x += size.width + spacing
        }
    }
}

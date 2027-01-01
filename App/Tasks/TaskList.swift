import ProxmoxKit
import SwiftUI

/// Tasks, newest first, and the ways to find one.
struct TaskList: View {
    let tasks: [TaskRecord]
    let shown: [TaskRecord]
    /// What a task is about, where it is not obvious.
    let subject: (TaskRecord) -> TaskRow.Subject?
    let selection: TaskID?
    @Binding var filter: TaskFilter
    let select: (TaskID) -> Void

    @State private var unfolded: Set<TaskID> = []
    @State private var position = ScrollPosition()
    @FocusState private var isFocused: Bool

    var body: some View {
        let groups = TaskGroup.grouping(shown)
        let rowCount = groups.reduce(0) { $0 + $1.stretches.count }
        Block(title: filter.family?.title ?? "Historique", detail: String(shown.count)) {
            if shown.isEmpty {
                EmptyLine(symbol: "checkmark", text: filter.onlyFailures ? "Aucun échec" : "Rien de ce type")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2, pinnedViews: .sectionHeaders) {
                        ForEach(groups) { group in
                            Section {
                                ForEach(lines(of: group), content: row)
                            } header: {
                                if let title = group.title() { MonthTitle(text: title) }
                            }
                        }
                    }
                }
                .scrollPosition($position)
                // One that fills any window need not be measured.
                .frame(idealHeight: rowCount > 40 ? 3000 : nil)
                .padding(.horizontal, -10)
                .focusable()
                .focusEffectDisabled()
                .focused($isFocused)
                .onMoveCommand { direction in
                    guard let next = line(after: selection, in: groups, toward: direction) else { return }
                    select(next)
                    // On the way up, with the one above: the name of the month would cover the first.
                    position.scrollTo(id: direction == .up ? line(after: next, in: groups, toward: .up) ?? next : next)
                }
                .onAppear { reveal(in: groups) }
            }
        } actions: {
            if failures > 0 || filter.onlyFailures {
                FailureToggle(count: failures, isOn: $filter.onlyFailures)
            }
            if families.count > 1 {
                IconMenu(symbol: filter.family == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill", title: "Choisir un type de tâche") {
                    Picker("Type", selection: $filter.family) {
                        Text("Tout").tag(TaskFamily?.none)
                        ForEach(families) { Text($0.title).tag(Optional($0)) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
        }
    }

    @ViewBuilder private func row(_ line: Line) -> some View {
        switch line {
        case .stretch(let stretch):
            TaskRow(
                stretch: stretch, subject: subject(stretch.latest),
                isSelected: stretch.latest.id == selection || !isUnfolded(stretch) && stretch.tasks.contains { $0.id == selection },
                isUnfolded: isUnfolded(stretch)
            ) {
                choose(stretch.latest.id)
                if !stretch.earlier.isEmpty { withAnimation(Motion.layout) { unfolded.formSymmetricDifference([stretch.id]) } }
            }
        case .moment(let task):
            TaskMomentRow(task: task, isSelected: task.id == selection) { choose(task.id) }
        }
    }

    /// From top to bottom.
    private func lines(of group: TaskGroup) -> [Line] {
        group.stretches.flatMap { [.stretch($0)] + (isUnfolded($0) ? $0.earlier.map(Line.moment) : []) }
    }

    private func isUnfolded(_ stretch: TaskStretch) -> Bool { unfolded.contains(stretch.id) }

    /// Somebody may have come for one that is far down, or folded with others.
    private func reveal(in groups: [TaskGroup]) {
        guard let selection, selection != shown.first?.id else { return }
        if let stretch = groups.lazy.flatMap(\.stretches).first(where: { $0.earlier.contains { $0.id == selection } }) { unfolded.insert(stretch.id) }
        position.scrollTo(id: selection, anchor: .center)
    }

    private func choose(_ task: TaskID) {
        select(task)
        // So that the arrows go on from here.
        isFocused = true
    }

    /// The one above or below.
    private func line(after task: TaskID?, in groups: [TaskGroup], toward direction: MoveCommandDirection) -> TaskID? {
        let lines = groups.flatMap(lines).map(\.id)
        let step = switch direction {
        case .up: -1
        case .down: 1
        default: 0
        }
        guard step != 0, let index = lines.firstIndex(where: { $0 == task }), lines.indices.contains(index + step) else { return nil }
        return lines[index + step]
    }

    private var failures: Int { tasks.count { (filter.family == nil || $0.family == filter.family) && $0.failure != nil } }
    private var families: [TaskFamily] { TaskFamily.allCases.filter { family in tasks.contains { $0.family == family } } }
}

private enum Line: Identifiable {
    case stretch(TaskStretch)
    /// One of a repetition that has been unfolded.
    case moment(TaskRecord)

    /// The task that choosing it shows.
    var id: TaskID {
        switch self {
        case .stretch(let stretch): stretch.latest.id
        case .moment(let task): task.id
        }
    }
}

/// Stays in view as long as its month does.
private struct MonthTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .background(Theme.block)
    }
}

/// How many went wrong, and only those once pressed.
private struct FailureToggle: View {
    let count: Int
    @Binding var isOn: Bool
    @State private var isHovered = false

    var body: some View {
        Button { withAnimation(Motion.layout) { isOn.toggle() } } label: {
            Text(count < 2 ? "\(count) échec" : "\(count) échecs")
                .font(.label)
                .monospacedDigit()
                .fixedSize()
                .foregroundStyle(isOn ? Theme.onDanger : Theme.danger)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(isOn ? Theme.danger : Theme.block.mix(with: Theme.danger, by: isHovered ? 0.24 : 0.17), in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .help(isOn ? "Tout montrer" : "Ne montrer que les échecs")
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

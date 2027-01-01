import ProxmoxKit
import SwiftUI

/// The last things done to the machine, and how they went.
struct LatestTasksBlock: View {
    let tasks: Reading<[TaskRecord]>
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Block(title: "Dernières tâches") {
            ReadingView(reading: tasks) { tasks in
                if tasks.isEmpty {
                    Text("Aucune tâche pour l’instant")
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(tasks.prefix(5)) { task in
                            LatestTaskRow(task: task) { navigator.open(navigator.place.subject, tab: .tasks, on: task.id) }
                        }
                    }
                }
            }
        } actions: {
            // Its words end where the lines do.
            Button("Tout voir") { navigator.open(navigator.place.subject, tab: .tasks) }.buttonStyle(.quiet).padding(.trailing, -12)
        }
    }
}

private struct LatestTaskRow: View {
    let task: TaskRecord
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                state
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 12) {
                        Text(task.title).font(.label).foregroundStyle(Theme.ink)
                        Spacer(minLength: 0)
                        Text(task.startedAt.precise).foregroundStyle(Theme.secondary)
                        Text(task.duration ?? "en cours")
                            .foregroundStyle(task.isRunning ? Theme.secondary : Theme.ink)
                            .frame(width: 56, alignment: .trailing)
                    }
                    if let failure = task.failure { Text(failure).font(.small).foregroundStyle(Theme.danger).truncationMode(.tail) }
                }
            }
            .font(.text)
            .monospacedDigit()
            .lineLimit(1)
            .padding(.vertical, 11)
            .padding(.horizontal, 10)
            .background(isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
    }

    @ViewBuilder private var state: some View {
        if task.isRunning {
            ProgressView().controlSize(.mini).accessibilityLabel("En cours")
        } else if task.failure == nil {
            Image(systemName: "checkmark").foregroundStyle(Theme.good).accessibilityLabel("Réussie")
        } else {
            Image(systemName: "xmark").foregroundStyle(Theme.danger).accessibilityLabel("Échouée")
        }
    }
}

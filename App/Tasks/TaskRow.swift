import ProxmoxKit
import SwiftUI

/// A line of the list. A success is quiet, a failure says why.
struct TaskRow: View {
    enum Subject {
        case machine(name: String)
        /// A machine that is gone, a service, a file.
        case other(String)
    }

    let stretch: TaskStretch
    /// Where it is not obvious.
    let subject: Subject?
    let isSelected: Bool
    let isUnfolded: Bool
    let select: () -> Void

    @State private var isHovered = false

    private var task: TaskRecord { stretch.latest }

    var body: some View {
        Button(action: select) {
            HStack(alignment: .top, spacing: 12) {
                // On the surface of a choice, a tile without colour would not show.
                IconTile(symbol: task.symbol, tint: task.failure != nil ? Theme.danger : task.isRunning ? Theme.accent : isSelected ? Theme.ink : nil)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(task.title)
                            .font(.label)
                            .foregroundStyle(Theme.ink)
                        Spacer(minLength: 8)
                        Text(task.startedAt.brief)
                    }
                    HStack(spacing: 10) {
                        switch subject {
                        case .machine(let name): Text(name).foregroundStyle(Theme.ink)
                        case .other(let name): Text(name)
                        case nil: EmptyView()
                        }
                        if !stretch.earlier.isEmpty { Text("\(stretch.tasks.count) fois") }
                        Text(task.user)
                        if task.isRunning {
                            Text("En cours").foregroundStyle(Theme.accent)
                        } else if stretch.earlier.isEmpty, let duration = task.duration {
                            Text(duration)
                        }
                        Spacer(minLength: 0)
                        if !stretch.earlier.isEmpty {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .rotationEffect(.degrees(isUnfolded ? 90 : 0))
                        }
                    }
                    if let failure = task.failure {
                        Text(failure)
                            .foregroundStyle(Theme.danger)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.top, 2)
                    }
                }
                .font(.small)
                .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .monospacedDigit()
            .padding(10)
            .background(isSelected ? Theme.control : isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One of the times in a stretch.
struct TaskMomentRow: View {
    let task: TaskRecord
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack {
                Text(task.startedAt.precise)
                Spacer()
                Text(task.duration ?? "")
            }
            .font(.small)
            .monospacedDigit()
            .foregroundStyle(isSelected || isHovered ? Theme.ink : Theme.secondary)
            .padding(.leading, 54)
            .padding(.trailing, 10)
            .frame(height: 28)
            .background(isSelected ? Theme.control : isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

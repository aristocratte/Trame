import AppKit
import ProxmoxKit
import SwiftUI

/// What a task was, and all it wrote, as it writes it.
struct TaskLogBlock: View {
    let session: ServerSession
    let task: TaskRecord
    /// The way to the machine it is about, where it is not obvious.
    let machine: Machine?

    @State private var log: Reading<[String]> = .pending
    @Environment(Navigator.self) private var navigator

    private struct Version: Hashable {
        let id: TaskID
        let isRunning: Bool
    }

    var body: some View {
        Block(title: task.title) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 18) {
                    StateText(text: state.text, color: state.color)
                    Text(task.startedAt.precise).fixedSize()
                    if let duration = task.duration { Text(duration).fixedSize() }
                    // The only one that can be long.
                    Text(task.user)
                }
                .font(.text)
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(Theme.secondary)
                if let failure = task.failure(in: log.value ?? []) { Explanation(text: failure) }
                if task.isRunning { WorkStrokes(share: TaskProgress.share(in: log.value ?? [])) }
                if case .failed(let reason) = log {
                    Explanation(text: reason)
                } else {
                    // Once read, it opens at its end.
                    LogText(lines: log.value)
                        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
                        .id(log.value == nil)
                }
            }
        } actions: {
            if let machine {
                Button { navigator.open(.machine(machine.id)) } label: { Label(machine.name, systemImage: machine.symbol) }
                    .buttonStyle(.quiet)
            }
            if let lines = log.value, !lines.isEmpty {
                IconButton(symbol: "square.on.square", title: "Copier le journal") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
                }
            }
        }
        .task(id: Version(id: task.id, isRunning: task.isRunning)) { await follow() }
    }

    private var state: (text: String, color: Color) {
        if task.isRunning { return ("En cours", Theme.accent) }
        if task.failure != nil { return ("Échec", Theme.danger) }
        // `TASK WARNINGS: 2`
        return log.value?.last.map({ LogLine($0).tone }) == .warning ? ("Avertissements", Theme.warning) : ("Réussie", Theme.good)
    }

    private func follow() async {
        repeat {
            do { log = .ready(try await session.link.log(of: task.id)) } catch .cancelled { return } catch { log = .failed(error.explanation) }
            guard task.isRunning else { return }
            try? await Task.sleep(for: .seconds(1))
        } while !Task.isCancelled
    }
}

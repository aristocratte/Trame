import ProxmoxKit
import SwiftUI

/// How far a task is, and the last thing it wrote.
struct RunningTaskGauge: View {
    let session: ServerSession
    /// `nil` until the server has it in its list.
    let task: TaskRecord?
    @State private var log: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WorkStrokes(share: TaskProgress.share(in: log), height: nil)
                // As tall as what is beside it.
                .frame(minHeight: 26, idealHeight: 26, maxHeight: 64)
            Text(log.last.map { LogLine($0).text.trimmingCharacters(in: .whitespaces) } ?? " ")
                .font(.code)
                .lineLimit(1)
                .foregroundStyle(Theme.secondary)
                .frame(height: 15)
        }
        .task(id: task?.id) {
            guard let task else { return }
            while !Task.isCancelled {
                if let lines = try? await session.link.log(of: task.id) { log = lines }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

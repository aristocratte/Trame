import ProxmoxKit
import SwiftUI

/// What the whole server has been doing.
struct TasksPage: View {
    let session: ServerSession
    /// The one to open on, rather than the latest.
    var opened: TaskID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Tâches", state: running, facts: facts) {
                IconTile(symbol: "list.bullet", side: 42)
            } commands: {
                EmptyView()
            }
            TaskBrowser(session: session, tasks: session.tasks, opened: opened, namesMachines: true)
                .padding(.horizontal, Spacing.page)
                .padding(.top, 14)
                .padding(.bottom, Spacing.page)
        }
    }

    private var running: (text: String, color: Color)? {
        let count = session.tasks.count(where: \.isRunning)
        return count == 0 ? nil : ("\(count) en cours", Theme.accent)
    }

    private var facts: [String] {
        [session.tasks.last.map { "Depuis le \($0.startedAt.precise)" }].compactMap(\.self)
    }
}

import ProxmoxKit
import SwiftUI

/// Everything done to one machine that the server still remembers.
struct MachineTasksPage: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    /// The one to open on, rather than the latest.
    var opened: TaskID?

    var body: some View {
        ReadingView(reading: file.tasks) { tasks in
            // What was read when the page opened, and what has started since.
            TaskBrowser(session: session, tasks: tasks.updated(with: session.tasks.filter { $0.subject == String(machine.id) }), opened: opened)
                .containerRelativeFrame(.vertical, alignment: .top) { height, _ in height - margin }
                .padding(.bottom, margin - Self.room)
        }
    }

    /// What the page of a machine leaves at its end for the bar of changes. Without changes, there is no bar.
    private static let room = 84.0
    private var margin: Double { ChangesBar.isShown(for: file, on: machine) ? Self.room : Spacing.page }
}

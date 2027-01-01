import AppKit

/// What only the application itself is told: that it starts, and that it is about to end.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let library = ServerLibrary.ofThisMac()
    let files = MachineFiles()

    func applicationDidFinishLaunching(_ notification: Notification) { Appearance.chosen.apply() }

    private var departure: Departure { Departure(from: library.sessions, leaving: files, installing: UpdatesDesk.underInstallation) }

    /// Closing the window is no reason to stop what is under way.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { departure.losses.isEmpty }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { departure.isAllowed() ? .terminateNow : .terminateCancel }
}

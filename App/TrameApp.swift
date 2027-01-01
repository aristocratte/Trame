import SwiftUI

@main
struct TrameApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var consoles = Consoles()

    var body: some Scene {
        Window("Trame", id: "main") {
            MainWindow(library: delegate.library, consoles: consoles, files: delegate.files)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1340, height: 860)
        .commands { AppCommands(library: delegate.library) }

        ConsoleWindows(sessions: delegate.library.sessions, consoles: consoles)

        Settings { SettingsView() }
    }
}

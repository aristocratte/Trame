/// The two ways into a machine.
nonisolated enum ConsoleKind: Hashable, Sendable {
    /// Its picture, its keyboard and its pointer.
    case screen
    /// Text: the serial port of a virtual machine, the login of a container.
    case terminal

    var title: String {
        switch self {
        case .screen: "Écran"
        case .terminal: "Terminal"
        }
    }
}

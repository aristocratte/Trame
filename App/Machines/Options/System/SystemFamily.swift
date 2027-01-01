/// The systems of a virtual machine by the few kinds people think of. Each holds the versions Proxmox tells apart.
nonisolated enum SystemFamily: CaseIterable, Sendable {
    case linux, windows, solaris, other

    /// One that nobody here knows is something else.
    init(of system: String) {
        self = Self.allCases.first { $0.versions.contains { $0.value == system } } ?? .other
    }

    var title: String {
        switch self {
        case .linux: "Linux"
        case .windows: "Windows"
        case .solaris: "Solaris"
        case .other: "Autre"
        }
    }

    /// Newest first, each with the name that tells it from the others of its kind.
    var versions: [Choice<String>] {
        switch self {
        case .linux: [Choice("l26", "2.6 et suivants"), Choice("l24", "2.4")]
        case .windows: GuestSystem.virtualMachine.filter { $0.value.hasPrefix("w") }
        case .solaris: GuestSystem.virtualMachine.filter { $0.value == "solaris" }
        case .other: GuestSystem.virtualMachine.filter { $0.value == "other" }
        }
    }
}

import ProxmoxKit

/// Whether a container asks who is there before it lets anybody in its console.
nonisolated enum ConsoleLogin: Hashable {
    /// `tty`, what Proxmox does unless told otherwise, or `console`.
    case asked
    /// For the last time: a running container only takes the change at its next start.
    case askedUntilNextStart
    /// `shell`: whoever opens it is root.
    case skipped

    init(_ inventory: Inventory) {
        self = if inventory.running.opensShell { .skipped } else if inventory.stored.opensShell { .askedUntilNextStart } else { .asked }
    }
}

private nonisolated extension Configuration {
    var opensShell: Bool { self[.consoleMode] == ConsoleMode.shell.rawValue }
}

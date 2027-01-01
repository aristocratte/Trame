import ProxmoxKit

/// The way into the server itself, without going through a machine.
nonisolated protocol HostShellLink: Sendable {
    func shell(of node: Node.ID, running program: HostProgram) async throws(ProxmoxError) -> any TerminalLine
}

nonisolated extension ProxmoxClient: HostShellLink {}

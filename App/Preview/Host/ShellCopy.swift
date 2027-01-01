import ProxmoxKit

/// Nobody answers behind a copy.
actor ShellCopy: HostShellLink {
    init(beside link: RecordedLink) {}

    func shell(of node: Node.ID, running program: HostProgram) throws(ProxmoxError) -> any TerminalLine { throw .rejected("Cette copie ne parle pas au serveur.") }
}

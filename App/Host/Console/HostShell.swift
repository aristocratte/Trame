import Observation
import ProxmoxKit

/// A terminal open on a host. It stays open when it is not on show.
@Observable
final class HostShell {
    let host: Node.ID
    let program: HostProgram
    private(set) var call: ConsoleCall?

    init(_ program: HostProgram, on host: Node.ID) { (self.program, self.host) = (program, host) }

    func dial(over link: any HostShellLink) {
        call?.hangUp()
        call = ConsoleCall(terminal: { [host, program] () async throws(ProxmoxError) in try await link.shell(of: host, running: program) })
    }

    func hangUp() {
        call?.hangUp()
        call = nil
    }

    /// Whether what was run has come to its end.
    var isOver: Bool { if case .ended(.hungUp)? = call?.stage { true } else { false } }
}

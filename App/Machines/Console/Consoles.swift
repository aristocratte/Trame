import Observation
import ProxmoxKit

/// The console of each machine, from the first time it is looked at until the app quits.
///
/// Above every window: the page of a machine and the window of its console show the same one.
@Observable
final class Consoles {
    /// A machine, among those of all servers.
    nonisolated struct Place: Hashable, Codable {
        let server: ServerSession.ID
        let machine: Machine.ID
    }

    @ObservationIgnored private var byPlace: [Place: MachineConsole] = [:]
    /// Those of the servers themselves.
    @ObservationIgnored private var shells: [ServerSession.ID: [Node.ID: HostShell]] = [:]

    func console(at place: Place) -> MachineConsole {
        if let console = byPlace[place] { return console }
        let console = MachineConsole()
        byPlace[place] = console
        return console
    }

    func shell(of host: Node.ID, on server: ServerSession.ID) -> HostShell {
        if let shell = shells[server]?[host] { return shell }
        let shell = HostShell(.shell, on: host)
        shells[server, default: [:]][host] = shell
        return shell
    }

    /// Hangs up on the servers that are no longer there.
    func forget(allBut servers: [ServerSession.ID]) {
        for (place, console) in byPlace where !servers.contains(place.server) {
            console.hangUp()
            byPlace[place] = nil
        }
        for (server, open) in shells where !servers.contains(server) {
            for shell in open.values { shell.hangUp() }
            shells[server] = nil
        }
    }
}

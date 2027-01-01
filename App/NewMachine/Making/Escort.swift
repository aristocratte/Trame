import ProxmoxKit

/// Takes the window along with a machine that is being made, unless somebody has gone elsewhere in the meantime.
struct Escort {
    let navigator: Navigator
    let server: ServerSession.ID

    func isAt(_ machine: Machine.ID) -> Bool { navigator.place == Place(server: server, subject: .machine(machine)) }

    func lead(from machine: Machine.ID, to subject: Place.Subject, tab: MachineTab? = nil) {
        if isAt(machine) { navigator.open(subject, tab: tab) }
    }
}

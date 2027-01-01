import Observation
import ProxmoxKit

/// The file of each machine opened since the window is there: what is being changed in one waits while another is on show.
@Observable
final class MachineFiles {
    @ObservationIgnored private var byPlace: [Place: MachineFile] = [:]

    func file(of machine: Machine.ID, on server: ServerSession.ID) -> MachineFile {
        let place = Place(server: server, subject: .machine(machine))
        if let file = byPlace[place] { return file }
        let file = MachineFile()
        byPlace[place] = file
        return file
    }

    /// The number of a machine that is gone may be given to another one.
    func forget(allBut machines: [Machine.ID], on server: ServerSession.ID) {
        byPlace = byPlace.filter { place, _ in
            guard place.server == server, case .machine(let id) = place.subject else { return true }
            return machines.contains(id)
        }
    }
}

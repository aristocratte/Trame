import Observation
import ProxmoxKit

/// The console of one machine, wherever it shows: on the page of the machine, or in a window of its own.
///
/// What is open stays open when neither is on screen. It closes when the machine goes off.
@Observable
final class MachineConsole {
    /// The one somebody has chosen. `nil`: the first that the machine offers.
    var choice: ConsoleKind?
    /// Whether it has left the page for a window of its own.
    var isInWindow = false
    private(set) var calls: [ConsoleKind: ConsoleCall] = [:]
    /// Waits for the machine to go off, as long as there is something to close.
    @ObservationIgnored private var watch: Task<Void, Never>?

    /// Takes the place of the call there was.
    func start(_ call: ConsoleCall, on machine: Machine.ID, of session: ServerSession) {
        calls[call.kind]?.hangUp()
        calls[call.kind] = call
        // Again for each call: the session is another one when the server has been opened again.
        watch?.cancel()
        watch = Task { [weak self] in
            // The list of machines is a few seconds late on one that has just been started: it has to have been on to go off.
            var wasOn = false
            for await isOff in Observations({ session.hasOff(machine) }) {
                if !isOff { wasOn = true } else if wasOn { break }
            }
            if !Task.isCancelled { self?.hangUp() }
        }
    }

    func hangUp() {
        for call in calls.values { call.hangUp() }
        calls = [:]
        watch?.cancel()
        watch = nil
    }
}

extension ServerSession {
    /// Off for sure, or gone. A host that does not answer says nothing about its machines.
    fileprivate func hasOff(_ machine: Machine.ID) -> Bool {
        guard let snapshot else { return false }
        return switch snapshot.machine(machine)?.state {
        case .stopped, .template, nil: true
        case .running, .paused, .unknown: false
        }
    }
}

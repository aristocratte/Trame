import Foundation
import Observation
import ProxmoxKit

/// Where the window is. Remembered between two launches.
@Observable
final class Navigator {
    private(set) var place: Place {
        didSet { memory?.set(place.rawValue, forKey: Self.placeKey) }
    }
    /// The face of a machine on show. It stays the same from one machine to the next, so that they can be compared.
    private(set) var tab: MachineTab {
        didSet { memory?.set(tab.rawValue, forKey: Self.tabKey) }
    }
    /// The one that was pressed somewhere else, for the page of the tasks to open on it. Forgotten as soon as one goes anywhere.
    private(set) var task: TaskID?
    /// Whether the search is open over the page.
    var isSearching = false

    private static let placeKey = "place"
    private static let tabKey = "machine.tab"

    /// `nil` for one that begins at the beginning and leaves no trace.
    @ObservationIgnored private let memory: UserDefaults?

    init(server: ServerSession.ID, memory: UserDefaults? = .standard) {
        self.memory = memory
        let place = memory?.string(forKey: Self.placeKey).flatMap(Place.init) ?? Place(server: server, subject: .server)
        self.place = place
        tab = Self.tab(memory?.string(forKey: Self.tabKey).flatMap(MachineTab.init) ?? .summary, of: place.subject)
    }

    /// On the same server.
    func open(_ subject: Place.Subject, tab: MachineTab? = nil, on task: TaskID? = nil) {
        go(to: Place(server: place.server, subject: subject), tab: tab ?? self.tab)
        self.task = task
    }

    func open(_ place: Place) {
        go(to: place, tab: tab)
        task = nil
    }

    /// Whatever section was on show for the last machine, a new one starts with what it is made of.
    func openNewMachine() { open(.newMachine, tab: .summary) }

    private func go(to place: Place, tab: MachineTab) {
        self.place = place
        self.tab = Self.tab(tab, of: place.subject)
    }

    /// A machine that is not there yet has fewer sections than the others.
    private static func tab(_ wanted: MachineTab, of subject: Place.Subject) -> MachineTab {
        subject.sections.isEmpty || subject.sections.contains(wanted) ? wanted : .summary
    }
}

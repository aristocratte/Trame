import ProxmoxKit

/// A row of the sidebar, as the arrows go from one to the next.
nonisolated struct Stop: Hashable {
    let subject: Place.Subject
    /// `nil` for a machine that is closed: whatever section is on show.
    var tab: MachineTab?

    init(_ subject: Place.Subject, _ tab: MachineTab? = nil) {
        (self.subject, self.tab) = (subject, tab)
    }

    /// The one on show.
    @MainActor init(_ navigator: Navigator) {
        let subject = navigator.place.subject
        self.init(subject, subject.sections.isEmpty ? nil : navigator.tab)
    }

    /// - Parameter hasDraft: whether a machine that is being prepared has its row, after those that are there.
    static func all(
        in snapshot: ClusterSnapshot?, open: Place.Subject, hasDraft: Bool = false, showsMachines: Bool, showsStorages: Bool, showsHost: Bool = false
    ) -> [Stop] {
        let machines = showsMachines ? (snapshot?.machines ?? []).map { .machine($0.id) } + (hasDraft ? [.newMachine] : []) : [Place.Subject]()
        let storages = showsStorages ? (snapshot?.storages ?? []).map { .storage($0.id) } : [Place.Subject]()
        let host = showsHost ? HostSection.allCases.map(Place.Subject.host) : []
        return ([.server] + machines + storages + host + [.tasks]).flatMap { subject in
            subject == open && !subject.sections.isEmpty ? subject.sections.map { Stop(subject, $0) } : [Stop(subject)]
        }
    }
}

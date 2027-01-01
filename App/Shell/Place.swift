import ProxmoxKit

/// What the page is about.
nonisolated struct Place: Hashable {
    let server: ServerSession.ID
    let subject: Subject

    enum Subject: Hashable {
        case server
        case machine(Machine.ID)
        case newMachine
        case storage(Storage.ID)
        /// A part of the server itself.
        case host(HostSection)
        case tasks
    }
}

nonisolated extension Place.Subject {
    /// What opens under its row in the sidebar.
    var sections: [MachineTab] {
        switch self {
        case .machine: MachineTab.allCases
        // The others need a machine that is there.
        case .newMachine: [.summary, .hardware, .options]
        case .server, .storage, .host, .tasks: []
        }
    }
}

/// `aris`, `aris/machine/109`, `aris/storage/aris/local`: how the last place is remembered between two launches.
nonisolated extension Place: RawRepresentable {
    init?(rawValue: String) {
        let parts = rawValue.split(separator: "/", maxSplits: 2).map(String.init)
        guard let server = parts.first else { return nil }
        self.server = server
        subject = switch parts.count > 2 ? parts[1] : "" {
        case "machine": Machine.ID(parts[2]).map(Subject.machine) ?? .server
        case "new": .newMachine
        case "storage": .storage(parts[2])
        case "host": HostSection(rawValue: parts[2]).map(Subject.host) ?? .server
        case "tasks": .tasks
        default: .server
        }
    }

    var rawValue: String {
        switch subject {
        case .server: server
        case .machine(let id): "\(server)/machine/\(id)"
        case .newMachine: "\(server)/new/machine"
        case .storage(let id): "\(server)/storage/\(id)"
        case .host(let section): "\(server)/host/\(section.rawValue)"
        case .tasks: "\(server)/tasks/all"
        }
    }
}

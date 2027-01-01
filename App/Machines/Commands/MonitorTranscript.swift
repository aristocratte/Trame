import ProxmoxKit

/// What has been asked of a monitor, and what it has answered.
nonisolated struct MonitorTranscript {
    struct Exchange: Identifiable {
        let id: Int
        let command: String
        var answer = Reading<String>.pending
    }

    private(set) var exchanges: [Exchange] = []
    /// How far back the arrows have gone. `nil` for what is being typed.
    private var recalled: Int?

    /// - Returns: what its answer is to be given back with.
    mutating func ask(_ command: String) -> Exchange.ID {
        let id = (exchanges.last?.id ?? 0) + 1
        exchanges.append(Exchange(id: id, command: command))
        // Enough to read again what was just done.
        if exchanges.count > 100 { exchanges.removeFirst() }
        recalled = nil
        return id
    }

    mutating func answer(_ id: Exchange.ID, with answer: Reading<String>) {
        guard let index = exchanges.firstIndex(where: { $0.id == id }) else { return }
        exchanges[index].answer = answer
    }

    /// The command typed before the one on show, or after it. An empty one at the end.
    mutating func recall(_ step: Int) -> String? {
        // Nothing comes after what is being typed.
        if exchanges.isEmpty || recalled == nil && step > 0 { return nil }
        let index = (recalled ?? exchanges.count) + step
        guard index >= 0 else { return nil }
        recalled = index < exchanges.count ? index : nil
        return recalled.map { exchanges[$0].command } ?? ""
    }

    /// What a command amounts to, for those that stop the machine in the middle of what it does. `quit` looks like the way out of the monitor.
    static func cut(by command: String) -> MachineCommand? {
        switch command.split(separator: " ").first {
        case "quit", "q": .stop
        case "system_reset": .reset
        default: nil
        }
    }

    /// A few that read without touching anything, to start with.
    static let usual = ["info status", "info block", "info network", "info cpus", "help"]
}

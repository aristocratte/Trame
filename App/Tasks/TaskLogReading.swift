import ProxmoxKit

/// A line of a log, and how much it matters.
nonisolated struct LogLine: Hashable {
    enum Tone {
        case plain, good, warning, failure
    }

    /// `INFO: `, which most lines of a backup start with, and which says nothing.
    let prefix: String
    let text: String

    init(_ line: String) {
        prefix = line.hasPrefix("INFO: ") ? "INFO: " : ""
        text = String(line.dropFirst(prefix.count))
    }

    var tone: Tone {
        let start = text.lowercased()
        if start == "task ok" { return .good }
        if ["task error", "error", "fatal", "failed"].contains(where: start.hasPrefix) { return .failure }
        return ["task warning", "warn"].contains(where: start.hasPrefix) ? .warning : .plain
    }
}

nonisolated enum TaskFailure {
    /// Why it failed. A backup only says `job errors`: its log knows which.
    static func reason(_ told: String, in log: [String]) -> String {
        guard told == "job errors" else { return told }
        return log.compactMap { $0.firstMatch(of: /Backup of VM [0-9]+ failed - (.+)/)?.1 }.last.map(String.init) ?? told
    }
}

nonisolated extension TaskOutcome {
    /// What to say when it did not go well.
    var failure: String? {
        switch self {
        case .succeeded: nil
        case .failed(let told): told
        case .cutShort: "Interrompue avant la fin"
        }
    }
}

nonisolated extension TaskRecord {
    func failure(in log: [String]) -> String? { failure.map { TaskFailure.reason($0, in: log) } }
}

nonisolated enum TaskProgress {
    /// 0 to 1, from the last line that says how far the task is. `nil` for the many that do not.
    static func share(in log: [String]) -> Double? {
        for line in log.reversed() {
            // `INFO:  12% (9.6 GiB of 80.0 GiB) in 21s` for a backup, `progress 12% (read …)` to restore one,
            // `transferred 1.0 GiB of 80.0 GiB (1.25%)` for a disk, ` 1% 35.3M 17s` for a download.
            let percent = line.firstMatch(of: /^(INFO:|progress) +([0-9]+)% \(/).map { $0.2 }
                ?? line.firstMatch(of: /transferred .* \(([0-9]+(\.[0-9]+)?)%\)/).map { $0.1 }
                ?? line.firstMatch(of: /\s([0-9]+)% +[0-9.,]+[KMGT]?\s/).map { $0.1 }
            if let percent, let value = Double(percent) { return min(1, value / 100) }
        }
        return nil
    }
}

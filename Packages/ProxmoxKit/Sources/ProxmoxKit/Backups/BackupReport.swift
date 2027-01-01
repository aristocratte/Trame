import Foundation

/// What a backup task says of itself in its log, machine by machine.
public struct BackupReport: Hashable, Sendable {
    /// What it was asked, as options: `storage`, `mode`, and `vmid` for the machines.
    let command: [String: String]
    /// In the order it takes them. Those it has not come to yet are missing.
    public private(set) var machines: [Entry] = []

    public struct Entry: Hashable, Sendable, Identifiable {
        public let id: Machine.ID
        public fileprivate(set) var outcome = Outcome.running(share: nil)

        public enum Outcome: Hashable, Sendable {
            /// 0 to 1. `nil` for a container, which does not say.
            case running(share: Double?)
            /// The size is missing for a Proxmox Backup Server.
            case saved(size: Int64?)
            case failed(String)
        }

        public var isOver: Bool {
            if case .running = outcome { false } else { true }
        }

        public var failure: String? {
            if case .failed(let reason) = outcome { reason } else { nil }
        }

        public var size: Int64? {
            if case .saved(let size) = outcome { size } else { nil }
        }
    }

    public init(log: [String]) {
        command = log.lazy.compactMap { $0.firstMatch(of: /starting new backup job: vzdump(.*)/) }.first.map { Self.options(in: $0.1) } ?? [:]
        var size: Int64?
        for line in log {
            if let start = line.firstMatch(of: /Starting Backup of VM ([0-9]+)/), let id = Machine.ID(start.1) {
                size = nil
                machines.append(Entry(id: id))
            } else if let progress = line.firstMatch(of: /^INFO: +([0-9]+)% \(/), let percent = Double(progress.1) {
                settle(.running(share: min(1, percent / 100)))
            } else if let amount = line.firstMatch(of: /archive file size: ([0-9.]+)(KB|MB|GB|TB)/) {
                size = Self.bytes(amount.1, amount.2)
            } else if line.contains(/Finished Backup of VM [0-9]+/) {
                settle(.saved(size: size))
            } else if let failure = line.firstMatch(of: /Backup of VM ([0-9]+) failed - (.+)/) {
                settle(.failed(String(failure.2)))
            }
        }
    }

    private mutating func settle(_ outcome: Entry.Outcome) {
        if let last = machines.indices.last { machines[last].outcome = outcome }
    }

    private static func bytes(_ number: Substring, _ unit: Substring) -> Int64? {
        let power = ["KB", "MB", "GB", "TB"].firstIndex { $0 == unit } ?? 0
        return Double(number).flatMap { Int64(exactly: ($0 * pow(1024, Double(power + 1))).rounded()) }
    }
}

extension BackupReport {
    /// The job that ran it, going by what it was asked and when.
    ///
    /// Proxmox does not say: neither its list of tasks nor their logs name the job.
    public func job(among jobs: [BackupJob], startedAt start: Date, in timeZone: TimeZone) -> BackupJob? {
        guard !command.isEmpty else { return nil }
        /// The scheduler looks at its jobs every minute, and runs them without a word.
        func isDue(_ job: BackupJob) -> Bool {
            guard command["quiet"] == "1", let event = CalendarEvent(job.schedule) else { return false }
            return event.next(after: start.addingTimeInterval(-150), in: timeZone).map { $0 <= start } ?? false
        }
        let asked = command["vmid"].map { Set($0.split(separator: ",")) }
        return jobs.compactMap { job -> (job: BackupJob, likeness: Int)? in
            let options = job.options
            let isSameChoice = asked == options["vmid"].map { Set($0.split(separator: ",")) }
                && ["all", "exclude", "pool"].allSatisfy { command[$0] == options[$0] || command[$0] == "0" && options[$0] == nil }
            let isDue = isDue(job)
            guard isDue || isSameChoice && command["storage"] == options["storage"] && command["prune-backups"] == options["prune-backups"] else { return nil }
            // Two jobs can take the same machines to the same place.
            return (job, (isDue ? 100 : 0) + options.count { command[$0.key] == $0.value })
        }
        .max { $0.likeness < $1.likeness }?.job
    }

    /// Takes a command line apart: ` 100 109 --storage local --prune-backups 'keep-last=3'`.
    private static func options(in line: Substring) -> [String: String] {
        var (options, machines, name): ([String: String], [String], String?) = ([:], [], nil)
        for word in words(in: line) {
            if let option = name {
                options[option] = word
                name = nil
            } else if word.hasPrefix("--") {
                name = String(word.dropFirst(2))
            } else {
                machines.append(word)
            }
        }
        if !machines.isEmpty { options["vmid"] = machines.joined(separator: ",") }
        return options
    }

    /// As a shell would, with its quotes: `'l'\''heure'` is `l'heure`.
    private static func words(in line: Substring) -> [String] {
        var (words, word, quote): ([String], String?, Character?) = ([], nil, nil)
        var isEscaped = false
        for letter in line {
            if isEscaped {
                word = (word ?? "") + String(letter)
                isEscaped = false
            } else if letter == quote {
                quote = nil
            } else if quote == nil, letter == "'" || letter == "\"" {
                quote = letter
                word = word ?? ""
            } else if quote == nil, letter == "\\" {
                isEscaped = true
            } else if quote == nil, letter == " " {
                if let whole = word { words.append(whole) }
                word = nil
            } else {
                word = (word ?? "") + String(letter)
            }
        }
        return words + [word].compactMap { $0 }
    }
}

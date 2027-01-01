import Foundation

/// How a job is written. Each option is told once here, for reading and for writing.
extension BackupJob {
    private typealias Place<Value> = WritableKeyPath<BackupJob, Value> & Sendable

    private static let texts: [(option: String, place: Place<String>)] = [
        ("comment", \.comment), ("mailto", \.recipients), ("script", \.script), ("tmpdir", \.temporaryFolder), ("pbs-change-detection-mode", \.effort.changeDetection),
    ]
    private static let numbers: [(option: String, place: Place<Int?>)] = [
        ("bwlimit", \.effort.bandwidth), ("ionice", \.effort.diskPriority), ("zstd", \.effort.zstdThreads), ("pigz", \.effort.gzipThreads),
        ("lockwait", \.effort.patience), ("stopwait", \.effort.stopDelay),
    ]
    /// Only written when they are not as usual.
    private static let flags: [(option: String, place: Place<Bool>, usual: Bool)] = [
        ("protected", \.isProtected, false), ("repeat-missed", \.catchesUp, false), ("stdexcludes", \.skipsTemporaryFiles, true),
    ]
    /// Told by the rest of this file, or by Proxmox alone.
    private static let known = Set(texts.map { $0.option } + numbers.map { $0.option } + flags.map { $0.option } + [
        "id", "type", "digest", "next-run", "starttime", "dow", "notification-policy", "notification-target",
        "enabled", "schedule", "all", "exclude", "vmid", "pool", "node", "storage", "dumpdir", "prune-backups", "mode", "compress", "notes-template",
        "mailnotification", "notification-mode", "performance", "fleecing", "exclude-path",
    ])

    /// - Parameters:
    ///   - options: one text each, `prune-backups` being `keep-last=3,keep-daily=7`.
    ///   - paths: `exclude-path`, the only one that is a list.
    init(id: String, options: [String: String], paths: [String] = []) {
        self.id = id
        others = options.filter { !Self.known.contains($0.key) }
        schedule = options["schedule"] ?? ""
        isOn = options["enabled"] != "0"
        node = options["node"]
        machines = if let pool = options["pool"] { .pool(pool) } else if let machines = options["vmid"] { .only(Self.numbers(in: machines)) } else {
            .all(except: Self.numbers(in: options["exclude"] ?? ""))
        }
        // Without either, Proxmox writes on `local`.
        destination = options["dumpdir"].map(Destination.folder) ?? .storage(options["storage"] ?? "local")
        retention = options["prune-backups"].map { Retention(Fields($0)) }
        mode = options["mode"].flatMap(BackupOptions.Mode.init) ?? .snapshot
        // `1` is what LZO was called when there was nothing else.
        compression = options["compress"].flatMap { $0 == "1" ? .lzo : BackupOptions.Compression(rawValue: $0) } ?? .none
        notes = NotesTemplate.read(options["notes-template"] ?? "")
        skippedPaths = paths
        notice = options["notification-mode"].flatMap(Notice.init) ?? .automatic
        tellsFailuresOnly = options["mailnotification"] == "failure"

        let performance = Fields(options["performance"] ?? "")
        effort.workers = performance["max-workers"].flatMap(Int.init)
        effort.filesInMemory = performance["pbs-entries-max"].flatMap(Int.init)
        let fleecing = Fields(options["fleecing"] ?? "")
        effort.writeCache = Spelling<Bool>.flag.read(fleecing["enabled"] ?? fleecing.main ?? "0") == true ? fleecing["storage"] : nil

        for (option, place) in Self.texts { self[keyPath: place] = options[option] ?? "" }
        for (option, place) in Self.numbers { self[keyPath: place] = options[option].flatMap(Int.init) }
        for (option, place, usual) in Self.flags { self[keyPath: place] = options[option].flatMap(Spelling<Bool>.flag.read) ?? usual }
    }

    /// All but `exclude-path`. What is left out is up to the host.
    var options: [String: String] {
        var options = others
        options["schedule"] = schedule
        options["enabled"] = isOn ? "1" : "0"
        options["mode"] = mode.rawValue
        options["compress"] = compression.rawValue
        options.merge(machines.options) { $1 }
        options["node"] = node
        switch destination {
        case .storage(let name): options["storage"] = name
        case .folder(let path): options["dumpdir"] = path
        }
        options["prune-backups"] = retention?.text
        options["notes-template"] = notes.isEmpty ? nil : NotesTemplate.write(notes)
        options["notification-mode"] = notice == .automatic ? nil : notice.rawValue
        options["mailnotification"] = tellsFailuresOnly ? "failure" : nil
        options["fleecing"] = effort.writeCache.map { "enabled=1,storage=\($0)" }
        let performance = [("max-workers", effort.workers), ("pbs-entries-max", effort.filesInMemory)].compactMap { name, value in value.map { "\(name)=\($0)" } }
        options["performance"] = performance.isEmpty ? nil : performance.joined(separator: ",")

        for (option, place) in Self.texts where !self[keyPath: place].isEmpty { options[option] = self[keyPath: place] }
        for (option, place) in Self.numbers { options[option] = self[keyPath: place].map { String($0) } }
        for (option, place, usual) in Self.flags where self[keyPath: place] != usual { options[option] = usual ? "0" : "1" }
        return options
    }

    /// A list of machines, however it is separated.
    private static func numbers(in list: String) -> Set<Machine.ID> {
        Set(list.split { !$0.isNumber }.compactMap { Machine.ID($0) })
    }
}

extension BackupJob.Selection {
    fileprivate var options: [String: String] {
        switch self {
        case .all(let exceptions) where exceptions.isEmpty: ["all": "1"]
        case .all(let exceptions): ["all": "1", "exclude": exceptions.listed]
        case .only(let machines): ["vmid": machines.listed]
        case .pool(let name): ["pool": name]
        }
    }
}

extension Set<Machine.ID> {
    fileprivate var listed: String { sorted().map { String($0) }.joined(separator: ",") }
}

/// Proxmox takes notes on a single line, where `\n` starts another.
private enum NotesTemplate {
    static func read(_ text: String) -> String {
        var (notes, isEscaped) = ("", false)
        for letter in text {
            if isEscaped { notes.append(letter == "n" ? "\n" : letter) } else if letter != "\\" { notes.append(letter) }
            isEscaped = !isEscaped && letter == "\\"
        }
        return notes
    }

    static func write(_ notes: String) -> String {
        notes.replacing("\\", with: "\\\\").split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: "\\n")
    }
}

extension BackupJob {
    /// What makes it.
    var creation: Parameters {
        var parameters: Parameters = ["id": id]
        parameters.fill(with: options)
        parameters.add(skippedPaths, as: "exclude-path")
        return parameters
    }

    /// What runs it now: the same, without what says when.
    var run: Parameters {
        var parameters: Parameters = [:]
        parameters.fill(with: options.filter { !["enabled", "schedule", "repeat-missed", "comment", "node"].contains($0.key) })
        parameters.add(skippedPaths, as: "exclude-path")
        return parameters
    }

    /// What makes it out of another one. Nothing else is sent: somebody may have changed the rest in the meantime.
    func change(from old: BackupJob) -> Parameters {
        let (before, after) = (old.options, options)
        var values = after.filter { before[$0.key] != $0.value }
        // Proxmox puts the new selection beside what is left of the old one: it has to be whole.
        if machines != old.machines { values.merge(machines.options) { $1 } }
        // It refuses these two without the storage they are about.
        if values["notes-template"] != nil || values["protected"] != nil { values["storage"] = after["storage"] }

        var parameters: Parameters = [:]
        parameters.fill(with: values)
        var removals = Set(before.keys).subtracting(after.keys)
        if skippedPaths != old.skippedPaths {
            if skippedPaths.isEmpty { removals.insert("exclude-path") } else { parameters.add(skippedPaths, as: "exclude-path") }
        }
        parameters["delete"] = removals.listed
        return parameters
    }
}

extension Parameters {
    fileprivate mutating func fill(with options: [String: String]) {
        for (name, value) in options.sorted(by: { $0.key < $1.key }) { self[name] = value }
    }
}

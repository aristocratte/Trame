import Foundation
import ProxmoxKit

/// What has been done on the server, newest first.
nonisolated struct TaskJournal: Sendable {
    private var entries: [Entry]

    fileprivate struct Entry {
        var record: TaskRecord
        /// `nil` for one nobody has read.
        var log: [String]?
        /// How long it is meant to last: its lines come one after the other meanwhile.
        var span: DateInterval?
    }

    var records: [TaskRecord] { entries.map(\.record) }

    subscript(task: TaskID) -> TaskRecord? { entries.first { $0.record.id == task }?.record }

    func log(of task: TaskID) throws(ProxmoxError) -> [String] {
        guard let entry = entries.first(where: { $0.record.id == task }) else { throw .rejected("no such task '\(task.rawValue)'") }
        guard let log = entry.written else { throw .rejected("Ce relevé ne contient pas le journal de cette tâche.") }
        return log
    }

    mutating func open(_ kind: String, about subject: String, lasting duration: TimeInterval, writing lines: [String]) throws(ProxmoxError) -> TaskID {
        let start = Date.now
        // The number of the process is only that of the task.
        let upid = "UPID:\(RecordedServer.node):\(String(format: "%08X:00000000:%08X", entries.count, Int(start.timeIntervalSince1970))):\(kind):\(subject):root@pam:"
        let id = try TaskID(parsing: upid)
        let log = ["Copie locale : rien n’est envoyé au serveur."] + lines
        entries.insert(Entry(record: TaskRecord(id, .running), log: log, span: DateInterval(start: start, duration: duration)), at: 0)
        return id
    }

    mutating func close(_ task: TaskID, _ outcome: TaskOutcome) {
        guard let index = entries.firstIndex(where: { $0.record.id == task }) else { return }
        entries[index].record = TaskRecord(task, .ended(at: .now, outcome))
        entries[index].log?.append(outcome == .succeeded ? "TASK OK" : "TASK ERROR: \(outcome.failure ?? "")")
    }

    /// Closes a task before its time: the lines it had not written yet never are.
    mutating func interrupt(_ task: TaskID, _ outcome: TaskOutcome) {
        guard let index = entries.firstIndex(where: { $0.record.id == task }) else { return }
        entries[index].log = entries[index].written
        close(task, outcome)
    }
}

nonisolated extension TaskJournal.Entry {
    /// The lines there are by now.
    fileprivate var written: [String]? {
        guard let log, let span, record.state == .running, span.duration > 0 else { return log }
        // What takes time says how far it is. The other lines come almost at once.
        let weights = log.map { $0.contains("%") ? 5.0 : 1 }
        var spent = Date.now.timeIntervalSince(span.start) / span.duration * weights.reduce(0, +)
        let written = weights.prefix { weight in
            spent -= weight
            return spent >= 0
        }
        return Array(log.prefix(1 + written.count))
    }
}

nonisolated extension TaskRecord {
    /// Everything but the end of a task is in its identifier: `UPID:aris:0029A489:0F29D5D6:6B308956:vzstart:109:root@pam:`
    fileprivate init(_ id: TaskID, _ state: State) {
        let parts = id.rawValue.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        self.init(
            id: id, kind: parts[5], subject: parts[6].isEmpty ? nil : parts[6], user: parts[7],
            startedAt: Date(timeIntervalSince1970: Double(Int(parts[4], radix: 16) ?? 0)), state: state
        )
    }
}

nonisolated extension TaskJournal {
    /// What `aris` remembered on 27 December. The logs that were not read are missing.
    static let recorded = TaskJournal(entries: [
        ("UPID:aris:0029A489:0F29D5D6:6B308956:aptupdate::root@pam:", 1_798_343_000, []),
        ("UPID:aris:0002EDB7:0E923957:6B2F0536:aptupdate::root@pam:", 1_798_243_640, []),
        ("UPID:aris:00225C0D:0E12997B:6B2DBE7E:aptupdate::root@pam:", 1_798_160_000, []),
        ("UPID:aris:0003CDD1:0D9AD938:6B2C8BEE:aptupdate::root@pam:", 1_798_081_520, []),
        ("UPID:aris:003EE4ED:0A973241:6B24D480:vzdestroy:101:root@pam:", 1_797_575_808, [
            "  Logical volume \"vm-101-disk-0\" successfully removed.", "purging CT 101 from related configurations..",
        ]),
        ("UPID:aris:003EE480:0A972FE5:6B24D47A:vzstop:101:root@pam:", 1_797_575_807, []),
        ("UPID:aris:00000A01:00001841:6B09B814:qmstart:110:root@pam:", 1_795_799_064, ["generating cloud-init ISO"] + WorkLog.oldCertificates(in: 110)),
        ("UPID:aris:00000770:000006A9:6B09B7E7:vzstart:109:root@pam:", 1_795_799_060, []),
        ("UPID:aris:001A5CDA:1C8F6810:6AEACD53:qmresume:110:root@pam:", 1_793_772_883, nil),
        ("UPID:aris:00328A56:197F5A82:6AE2F626:qmresume:110:root@pam:", 1_793_259_046, nil),
        ("UPID:aris:00335308:108A6941:6ACC0838:vncproxy:110:root@pam:", 1_791_756_367, nil),
        ("UPID:aris:0027176A:0B9919AD:6ABF6106:vncproxy:110:root@pam:", 1_790_927_130, nil),
        ("UPID:aris:0000342D:0002DE2F:6AA1B778:qmstart:110:root@pam:", 1_788_983_161, nil),
    ].compactMap { upid, end, log in
        guard let id = try? TaskID(parsing: upid) else { return nil }
        return Entry(record: TaskRecord(id, .ended(at: Date(timeIntervalSince1970: end), .succeeded)), log: log.map { $0 + ["TASK OK"] })
    })
}

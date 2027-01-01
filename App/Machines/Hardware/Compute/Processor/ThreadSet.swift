/// Some of the threads of a host, as Proxmox writes them: `0,5,8-11`. Empty: any of them.
nonisolated struct ThreadSet: Equatable, Sendable {
    private(set) var threads: Set<Int> = []

    init() {}

    /// `nil` when it cannot be read.
    init?(_ text: String) {
        for part in text.filter({ !$0.isWhitespace }).split(separator: ",", omittingEmptySubsequences: false) where !text.isEmpty {
            let ends = part.split(separator: "-", omittingEmptySubsequences: false).map { $0.allSatisfy(\.isASCII) && $0.first?.isNumber == true ? Int($0) : nil }
            // Nobody has more threads than that, and `0-999999999` would take a while.
            guard let first = ends[0], let last = ends.count == 2 ? ends[1] : ends.count == 1 ? first : nil, first <= last, last < 8192 else { return nil }
            threads.formUnion(first...last)
        }
    }

    var isEmpty: Bool { threads.isEmpty }

    func contains(_ thread: Int) -> Bool { threads.contains(thread) }

    mutating func set(_ thread: Int, to isIn: Bool) {
        if isIn { threads.insert(thread) } else { threads.remove(thread) }
    }

    /// Neighbours in one go, as Proxmox writes them back.
    var text: String {
        var runs: [ClosedRange<Int>] = []
        for thread in threads.sorted() {
            if let last = runs.last, last.upperBound + 1 == thread { runs[runs.count - 1] = last.lowerBound...thread } else { runs.append(thread...thread) }
        }
        return runs.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }.joined(separator: ",")
    }

    /// Threads being typed for a host, as far as they go: `0,5,` says two of them. `nil` when it does not have them all.
    ///
    /// - Parameter count: how many it has. `nil` when it does not answer.
    init?(typing text: String, on count: Int?) {
        self.init(String(text.reversed().drop { ",- ".contains($0) }.reversed()))
        if let count, let last = threads.max(), last >= count { return nil }
    }

    /// What can be said of them.
    static func check(_ text: String, on count: Int?) -> TypingCheck {
        if text.isEmpty { return .empty }
        if ThreadSet(typing: text, on: nil) == nil { return .wrong("Des numéros, par exemple 0,5,8-11") }
        if let count, ThreadSet(typing: text, on: count) == nil { return .wrong("L’hôte s’arrête au thread \(count - 1)") }
        return ThreadSet(text) == nil ? .unfinished("Un numéro doit suivre") : .valid
    }
}

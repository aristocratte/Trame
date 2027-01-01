import Foundation
import ProxmoxKit

nonisolated extension JournalLine {
    /// Nobody says how grave a line is before version 9.2: its words do.
    var tone: LogLine.Tone {
        if message.contains(/(?i)\b(no|0|without) (error|failure|warning)s?\b/) { return .plain }
        if message.contains(/(?i)\b(error|failed|failure|fatal|panic|critical|segfault|out of memory)\b/) { return .failure }
        return message.contains(/(?i)\b(warn|warning|denied|refused|timeout|timed out|unable|cannot|invalid)\b/) ? .warning : .plain
    }

    /// `Dec 27` → `27 décembre`
    var frenchDay: String {
        let parts = day.split(separator: " ")
        guard parts.count == 2, let month = Self.months.firstIndex(of: String(parts[0])) else { return day }
        return "\(parts[1] == "1" || parts[1] == "01" ? "1er" : String(Int(parts[1]) ?? 0)) \(Self.frenchMonths[month])"
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let frenchMonths = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

    func matches(_ text: String) -> Bool { text.isEmpty || program.localizedStandardContains(text) || message.localizedStandardContains(text) }

    /// As it was written, or nearly.
    var plain: String { [day, time, program.isEmpty ? "" : "\(program):", message].filter { !$0.isEmpty }.joined(separator: " ") }
}

import Foundation

/// How a value is spelled in the text of an option.
struct Spelling<Value: Sendable>: Sendable {
    /// `nil` when the text makes no sense.
    let read: @Sendable (String) -> Value?
    /// `nil` when there is nothing to write.
    let write: @Sendable (Value) -> String?
}

extension Spelling where Value == Bool {
    /// Proxmox writes `1` and `0`. People also write `yes` or `off` in the file.
    static let flag = Spelling(read: { words[$0.lowercased()] }, write: { $0 ? "1" : "0" })
    /// For an option that forbids what the setting allows: `no-debug=1`.
    static let ban = Spelling(read: { flag.read($0).map(!) }, write: { flag.write(!$0) })

    private static let words = ["1": true, "on": true, "yes": true, "true": true, "0": false, "off": false, "no": false, "false": false]
}

extension Spelling where Value == Bool? {
    static let maybe = Spelling(read: { Spelling<Bool>.flag.read($0) }, write: { $0.flatMap(Spelling<Bool>.flag.write) })
}

extension Spelling where Value == String {
    static let text = Spelling(read: { $0 }, write: { $0.isEmpty ? nil : $0 })
    /// For what Proxmox wants escaped inside the option itself.
    static let percentEncoded = Spelling(read: { $0.removingPercentEncoding ?? $0 }, write: { $0.isEmpty ? nil : $0.percentEncoded })
}

extension Spelling where Value == Int {
    static let count = Spelling(read: { Int($0) }, write: { String($0) })
}

extension Spelling where Value == Int? {
    static let maybe = Spelling(read: { Int($0) }, write: { $0.map(String.init) })
}

extension Spelling where Value == Double? {
    /// The most of something, `nil` for as much as it wants. Proxmox also writes that as `0`.
    static let limit = Spelling(read: positive, write: { $0.flatMap { text(of: ($0 * 1000).rounded() / 1000) } })
    /// For what is counted, like operations per second.
    static let wholeLimit = Spelling(read: positive, write: { $0.flatMap { text(of: $0.rounded()) } })

    @Sendable private static func positive(_ text: String) -> Double?? {
        Double(text).map { $0 > 0 && $0.isFinite ? $0 : nil }
    }

    private static func text(of limit: Double) -> String? {
        guard limit > 0, limit.isFinite else { return nil }
        return Int(exactly: limit).map(String.init) ?? String(limit)
    }
}

extension Spelling where Value == Int64 {
    /// Bytes here, MiB there.
    static let mebibytes = Spelling(read: { Int64($0).map { $0 << 20 } }, write: { String($0 >> 20) })
}

extension Spelling where Value == Int64? {
    static let mebibytes = Spelling(read: { Spelling<Int64>.mebibytes.read($0) }, write: { $0.flatMap(Spelling<Int64>.mebibytes.write) })
}

extension Spelling where Value == [String] {
    /// Written with one separator, read with any of those Proxmox takes.
    static func list(_ separator: Character) -> Spelling {
        Spelling(
            read: { $0.split { $0 == "," || $0 == ";" || $0 == "\0" || $0.isWhitespace }.map(String.init) },
            write: { $0.isEmpty ? nil : $0.joined(separator: String(separator)) }
        )
    }
}

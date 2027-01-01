/// The version of a Debian package: `1:9.18.28-1~deb12u2`. They are in the order dpkg puts them in.
public struct DebianVersion: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let text: String

    public init(_ text: String) { self.text = text }

    public var description: String { text }

    /// `1:9.18.28-1~deb12u2` is version 9.18.28 as its authors call it, packaged for the first time, for the second numbering of the package.
    private var parts: (epoch: Int, upstream: Substring, revision: Substring) {
        let colon = text.firstIndex(of: ":")
        let rest = colon.map { text[text.index(after: $0)...] } ?? text[...]
        let dash = rest.lastIndex(of: "-")
        return (colon.flatMap { Int(text[..<$0]) } ?? 0, dash.map { rest[..<$0] } ?? rest, dash.map { rest[rest.index(after: $0)...] } ?? "")
    }

    /// The same without the number of times it was built from the same source: `1.10.0-3+b1` comes from `1.10.0-3`.
    var source: DebianVersion { DebianVersion(text.replacing(/\+b[0-9]+$/, with: "")) }

    public static func < (one: DebianVersion, other: DebianVersion) -> Bool {
        let (one, other) = (one.parts, other.parts)
        if one.epoch != other.epoch { return one.epoch < other.epoch }
        let upstream = compare(one.upstream, other.upstream)
        return (upstream == 0 ? compare(one.revision, other.revision) : upstream) < 0
    }

    /// Words and numbers in turn. A tilde comes before everything, even the end: `1.0~rc1` is older than `1.0`.
    private static func compare(_ one: Substring, _ other: Substring) -> Int {
        var (one, other) = (one.utf8[...], other.utf8[...])
        while !one.isEmpty || !other.isEmpty {
            while one.first.map(isDigit) == false || other.first.map(isDigit) == false {
                let difference = rank(one.first) - rank(other.first)
                if difference != 0 { return difference }
                (one, other) = (one.dropFirst(), other.dropFirst())
            }
            let (number, otherNumber) = (one.prefix(while: isDigit).drop { $0 == zero }, other.prefix(while: isDigit).drop { $0 == zero })
            if number.count != otherNumber.count { return number.count - otherNumber.count }
            if let (digit, otherDigit) = zip(number, otherNumber).first(where: { $0 != $1 }) { return Int(digit) - Int(otherDigit) }
            (one, other) = (one.drop(while: isDigit), other.drop(while: isDigit))
        }
        return 0
    }

    private static let zero = UInt8(ascii: "0")
    private static func isDigit(_ byte: UInt8) -> Bool { (zero...UInt8(ascii: "9")).contains(byte) }

    /// Letters come before the other signs.
    private static func rank(_ byte: UInt8?) -> Int {
        guard let byte, !isDigit(byte) else { return 0 }
        if byte == UInt8(ascii: "~") { return -1 }
        let isLetter = (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte | 0x20)
        return isLetter ? Int(byte) : Int(byte) + 256
    }
}

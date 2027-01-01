import Foundation

/// Amounts of memory as people say and type them. Proxmox only counts whole Mo.
nonisolated enum MemoryText {
    static let mebibyte: Int64 = 1 << 20
    static let gibibyte: Int64 = 1 << 30
    private static let tebibyte: Int64 = 1 << 40

    /// `10 Go`, `2,25 Go`, `3000 Mo`: never rounded, since it is what will be written.
    static func exact(_ bytes: Int64) -> (number: String, unit: String) {
        let (size, name) = [(tebibyte, "To"), (gibibyte, "Go")].first { bytes >= $0.0 && (bytes * 4).isMultiple(of: $0.0) } ?? (mebibyte, "Mo")
        let number = Double(bytes) / Double(size)
        return (number.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(.french)), name)
    }

    /// Reads `4`, `1,5 Go`, `1536 Mo`, `2g`. `nil` when it is not an amount.
    ///
    /// A number alone is in the unit of the amount it replaces, unless that makes no sense: nobody means 3 Mo, nor 512 Go on a host that has 16.
    static func read(_ text: String, insteadOf shown: Int64, on host: Int64?) -> Int64? {
        let compact = text.lowercased().filter { !$0.isWhitespace }.replacing(",", with: ".")
        let digits = compact.prefix { $0.isASCII && ($0.isNumber || $0 == ".") }
        guard let number = Double(digits), number < 1e6 else { return nil }
        let unit: Int64
        switch compact.dropFirst(digits.count) {
        case "m", "mo", "mb", "mio", "mib": unit = mebibyte
        case "g", "go", "gb", "gio", "gib": unit = gibibyte
        case "t", "to", "tb", "tio", "tib": unit = tebibyte
        case "" where shown < gibibyte: unit = number < 16 ? gibibyte : mebibyte
        case "": unit = number >= 128 && number * Double(gibibyte) > Double(host ?? .max) ? mebibyte : gibibyte
        default: return nil
        }
        return Int64((number * Double(unit / mebibyte)).rounded()) * mebibyte
    }
}

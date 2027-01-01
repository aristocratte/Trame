import Foundation

/// What `wget` writes while Proxmox fetches a file with it, without the blank lines it leaves out.
nonisolated struct WgetLog {
    let address: String
    /// Where the file is written until it is whole.
    let path: String
    let seconds: Double
    private let start = Date.now

    init(address: String, path: String, seconds: Double) {
        (self.address, self.path, self.seconds) = (address, path, seconds)
    }

    /// - Parameter room: what is left on the storage.
    /// - Returns: with the last line apart when it says what went wrong.
    func lines(for answer: InstallerShelf.Answer, leaving room: Int64) -> (log: [String], failure: String?) {
        let first = "--\(start.formatted(.serverTime))--  \(address)"
        // `https:`, `cdimage.debian.org`, then the path.
        let site = address.split(separator: "/").dropFirst().first?.split(separator: ":") ?? []
        let (host, port) = (site.first ?? "", site.dropFirst().first ?? (address.hasPrefix("https") ? "443" : "80"))
        let request = [
            // An address kept for examples: nobody looks the true one up.
            first, "Resolving \(host) (\(host))... 203.0.113.10", "Connecting to \(host) (\(host))|203.0.113.10|:\(port)... connected.",
        ]
        let sent = "HTTP request sent, awaiting response... "
        switch answer {
        case .unknownHost: return ([first, "Resolving \(host) (\(host))... failed: Name or service not known."], "wget: unable to resolve host address '\(host)'")
        case .notFound: return (request + [sent + "404 Not Found"], "\(start.formatted(.serverTime)) ERROR 404: Not Found.")
        case .file(let size):
            let found = request + [sent + "200 OK", "Length: \(size) (\(Self.length(size))) [application/octet-stream]", "Saving to: '\(path)'"]
            guard size <= room else { return (found, "Cannot write to '\(path)' (No space left on device).") }
            let speed = Self.speed(Double(size) / seconds)
            let last = "\((start + seconds).formatted(.serverTime)) (\(speed.dropLast()) \(speed.suffix(1))B/s) - '\(path)' saved [\(size)/\(size)]"
            return (found + rows(for: size) + [last], nil)
        }
    }

    /// A point for each mebibyte, and every thirty-two how far it is, how fast it goes and what is left to wait:
    /// ` 32768K ........ ........ ........ ........ 53% 11.1M 5s`
    private func rows(for size: Int64) -> [String] {
        let (point, points) = (Int64(1 << 20), 32)
        return stride(from: 0, to: size, by: Int(point) * points).map { start in
            let done = min(size, start + point * Int64(points))
            let row = (0..<points).map { ($0 % 8 == 0 ? " " : "") + (start + point * Int64($0 + 1) <= done ? "." : " ") }.joined()
            let wait = done == size ? String(format: "=%.1fs", seconds) : " \(Int((Double(size - done) / Double(size) * seconds).rounded()))s"
            return String(format: "%6lldK%@%3lld%% %5@%@", start >> 10, row, done * 100 / size, Self.speed(Double(size) / seconds), wait)
        }
    }

    /// Three digits: `9.87M`, `11.1M`, `375M`.
    private static func speed(_ bytes: Double) -> String {
        let (amount, unit) = scaled(bytes)
        return String(format: "%.\(amount >= 99.95 ? 0 : amount >= 9.995 ? 1 : 2)f", amount) + unit
    }

    /// `124M`, `3.1G`
    private static func length(_ size: Int64) -> String {
        let (amount, unit) = scaled(Double(size))
        return String(format: amount < 10 ? "%.1f" : "%.0f", amount) + unit
    }

    private static func scaled(_ bytes: Double) -> (Double, String) {
        var (amount, units) = (bytes / 1024, ["K", "M", "G"][...])
        while amount >= 1024, units.count > 1 { (amount, units) = (amount / 1024, units.dropFirst()) }
        return (amount, units.first ?? "")
    }
}

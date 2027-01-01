import Foundation

/// Something a host shares out between its machines: how it is counted, and how it is said.
nonisolated enum HostGood: Equatable, Sendable {
    /// Handed out several at a time when the machine has several sockets.
    case threads(by: Int)
    /// In bytes, by whole pages.
    case memory(by: Int64)

    /// With the pages of every machine that has not asked for larger ones.
    static let memory = HostGood.memory(by: MemoryText.mebibyte)

    var metric: Metric {
        switch self {
        case .threads: .processor
        case .memory: .memory
        }
    }

    var detents: Detents {
        switch self {
        case .threads(let several): .every(Double(several))
        case .memory(let page): .memory(by: Double(page))
        }
    }

    /// Proxmox refuses less.
    var least: Double {
        switch self {
        case .threads(let several): Double(several)
        case .memory(let page): Double(max(page, 16 * MemoryText.mebibyte))
        }
    }

    /// What the marks under a bar count: threads, or Go.
    var unit: Double {
        switch self {
        case .threads: 1
        case .memory: Double(MemoryText.gibibyte)
        }
    }

    /// `6` and `cœurs`, `1,5` and `Go`: exactly what a machine is given.
    func figure(_ amount: Double) -> (number: String, unit: String) {
        switch self {
        case .threads: (String(Int(amount)), amount < 2 ? "cœur" : "cœurs")
        case .memory: MemoryText.exact(Int64(amount))
        }
    }

    /// `3 threads`, `1,1 Go`: how much of a host, close enough to be read.
    func spoken(_ amount: Double) -> String {
        switch self {
        case .threads: "\(Int(amount))\u{00A0}\(amount < 2 ? "thread" : "threads")"
        case .memory: Amount.text(Int64(amount))
        }
    }

    /// `12`, `15,4 Go`: all a host has, under its bar. The threads around it are only counted.
    func end(_ total: Double) -> String {
        switch self {
        case .threads: String(Int(total))
        case .memory: spoken(total)
        }
    }

    /// What nobody has, or what is missing when more is promised than there is. In the future as long as the machine does not run with it.
    func balance(_ left: Double, isNow: Bool) -> String {
        guard left != 0 else { return isNow ? "Il ne reste rien" : "Il ne restera rien" }
        let verb = left > 0 ? (isNow ? "Il reste" : "Il restera") : (isNow ? "Il manque" : "Il manquera")
        return "\(verb) \(spoken(abs(left)))"
    }

    /// What was typed over an amount. `nil` when it cannot be one.
    func read(_ text: String, insteadOf amount: Double, on host: Double?) -> Double? {
        switch self {
        case .threads:
            Int(text.trimmingCharacters(in: .whitespaces).prefix(while: \.isNumber)).map { detents.nearest(to: Double($0)) }
        case .memory(let page):
            MemoryText.read(text, insteadOf: Int64(amount), on: host.map { Int64($0) }).map { (Double($0) / Double(page)).rounded() * Double(page) }
        }
    }
}

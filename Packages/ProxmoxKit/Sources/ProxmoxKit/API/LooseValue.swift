import Foundation

/// A type that can be read from what Proxmox sends.
///
/// Its Perl code types values loosely: `"10240"` for 10240, `1` for true, `2.0` for 2. All the leniency is in this file.
protocol LooseValue {
    /// Completes "expected …".
    static var expectation: String { get }

    init?(loose value: JSONValue)
}

extension String: LooseValue {
    static var expectation: String { "text" }

    init?(loose value: JSONValue) {
        switch value {
        case .string(let text): self = text
        // A machine named `110` can arrive as a number.
        case .integer(let number): self = String(number)
        case .number(let number): self = String(number)
        default: return nil
        }
    }
}

extension Double: LooseValue {
    static var expectation: String { "a number" }

    init?(loose value: JSONValue) {
        switch value {
        case .number(let number): self = number
        case .integer(let number): self = Double(number)
        case .string(let text):
            guard let number = Double(text), number.isFinite else { return nil }
            self = number
        default: return nil
        }
    }
}

extension Int64: LooseValue {
    static var expectation: String { "a whole number" }

    init?(loose value: JSONValue) {
        switch value {
        case .integer(let number): self = number
        case .string(let text) where Int64(text) != nil: self.init(text)
        default:
            // Averages of byte counts come with decimals.
            guard let number = Double(loose: value) else { return nil }
            self.init(exactly: number.rounded())
        }
    }
}

extension Int: LooseValue {
    static var expectation: String { Int64.expectation }

    init?(loose value: JSONValue) {
        guard let number = Int64(loose: value) else { return nil }
        self.init(exactly: number)
    }
}

extension Bool: LooseValue {
    static var expectation: String { "0 or 1" }

    init?(loose value: JSONValue) {
        if case .bool(let flag) = value {
            self = flag
            return
        }
        switch Int64(loose: value) {
        case 0: self = false
        case 1: self = true
        default: return nil
        }
    }
}

extension Date: LooseValue {
    static var expectation: String { "a date in seconds since 1970" }

    init?(loose value: JSONValue) {
        guard let seconds = Double(loose: value) else { return nil }
        self.init(timeIntervalSince1970: seconds)
    }
}

extension Duration: LooseValue {
    static var expectation: String { "a number of seconds" }

    init?(loose value: JSONValue) {
        // Not through Double: building a Duration from a huge one traps.
        guard let seconds = Int64(loose: value) else { return nil }
        self = .seconds(seconds)
    }
}

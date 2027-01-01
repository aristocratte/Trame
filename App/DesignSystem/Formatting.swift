import Foundation

/// Proxmox counts in powers of 1024, and so do people when they say that a machine has 4 Go of memory.
nonisolated enum Amount {
    private static let units = ["o", "Ko", "Mo", "Go", "To"]

    static func text(_ bytes: Int64) -> String {
        let (value, unit) = scaled(Double(bytes), like: Double(bytes))
        return "\(number(value))\u{00A0}\(unit)"
    }

    /// `8,3 / 10 Go`, with both figures in the unit of the total.
    static func text(_ used: Int64, of total: Int64) -> String {
        let (value, _) = scaled(Double(used), like: Double(total))
        return "\(number(value)) / \(text(total))"
    }

    static func perSecond(_ bytes: Double) -> String {
        "\(text(Int64(bytes.rounded())))/s"
    }

    static func number(_ value: Double) -> String {
        let digits = value < 100 && value.rounded() != value ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(0...digits)).locale(.french))
    }

    /// One decimal under 10 %, where a homelab spends its days.
    static func percent(_ fraction: Double) -> String {
        let value = fraction * 100
        return "\(number(value < 10 ? (value * 10).rounded() / 10 : value.rounded()))\u{00A0}%"
    }

    private static func scaled(_ value: Double, like reference: Double) -> (Double, String) {
        var value = value, reference = reference, unit = 0
        while reference >= 1024, unit < units.count - 1 {
            value /= 1024
            reference /= 1024
            unit += 1
        }
        return (value, units[unit])
    }
}

nonisolated extension String {
    /// `d’essai`, `de nas`
    var withDe: String {
        let first = first.map { String($0).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) } ?? ""
        return "aeiou".contains(first) && !first.isEmpty ? "d’\(self)" : "de \(self)"
    }
}

nonisolated extension Duration {
    /// `30 j`, `3 h`, `12 min`, `4 s`.
    var coarse: String {
        let seconds = Int(components.seconds)
        return switch seconds {
        case ..<60: "\(seconds)\u{00A0}s"
        case ..<3600: "\(seconds / 60)\u{00A0}min"
        case ..<86_400: "\(seconds / 3600)\u{00A0}h"
        default: "\(seconds / 86_400)\u{00A0}j"
        }
    }
}

nonisolated extension Date {
    /// `24 août 2026`
    var inFull: String { formatted(.dateTime.day().month(.wide).year().locale(.french)) }

    /// `27 oct. 2026, 02:41`
    var precise: String {
        formatted(.dateTime.day().month().year().hour().minute().locale(.french))
    }

    /// `16:41` today, `23 déc.` before.
    var brief: String {
        Calendar.current.isDateInToday(self)
            ? formatted(.dateTime.hour().minute().locale(.french))
            : formatted(.dateTime.day().month().locale(.french))
    }
}

nonisolated extension Locale {
    static let french = Locale(identifier: "fr_FR")
}

import ProxmoxKit
import SwiftUI

/// One line of a chart.
nonisolated struct UsageLine: Identifiable, Sendable {
    /// The same from one measure to another, so that a line bends into the next instead of being replaced.
    let id: Role
    let name: String
    /// After an amount: `349 o/s envoyés`.
    let participle: String
    let color: Color
    let value: @Sendable (UsageSample) -> Double

    enum Role { case main, other }
}

nonisolated extension Metric {
    /// Two for what goes both ways, the main one first.
    var lines: [UsageLine] {
        switch self {
        case .processor: [UsageLine(id: .main, name: title, participle: "", color: color) { $0.processor }]
        case .memory: [UsageLine(id: .main, name: title, participle: "", color: color) { Double($0.memory.used) }]
        case .network:
            [
                UsageLine(id: .main, name: "Reçu", participle: "reçus", color: color) { $0.received },
                UsageLine(id: .other, name: "Envoyé", participle: "envoyés", color: companion) { $0.sent },
            ]
        case .disk:
            [
                UsageLine(id: .main, name: "Écrit", participle: "écrits", color: color) { $0.written },
                UsageLine(id: .other, name: "Lu", participle: "lus", color: companion) { $0.read },
            ]
        }
    }

    func text(_ value: Double) -> String {
        switch self {
        case .processor: Amount.percent(value)
        case .memory: Amount.text(Int64(value))
        case .network, .disk: Amount.perSecond(value)
        }
    }

    func scale(for trace: UsageTrace) -> UsageScale {
        let peak = lines.map { trace.peak(of: $0.value) }.max() ?? 0
        return switch self {
        case .processor: .share(upTo: peak)
        // Its limit may have changed on the way.
        case .memory: .amount(of: max(peak, trace.peak { Double($0.memory.total) }))
        case .network, .disk: .speed(upTo: peak)
        }
    }
}

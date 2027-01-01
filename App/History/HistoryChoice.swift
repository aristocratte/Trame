import Foundation
import Observation
import ProxmoxKit

/// What a chart shows. Remembered, and the same from one machine to the next, so that they can be compared.
@Observable
final class HistoryChoice {
    var metric: Metric {
        didSet { UserDefaults.standard.set(metric.rawValue, forKey: Self.metricKey) }
    }
    var span: HistorySpan {
        didSet { UserDefaults.standard.set(span.rawValue, forKey: Self.spanKey) }
    }

    private static let metricKey = "history.metric"
    private static let spanKey = "history.span"

    init() {
        let defaults = UserDefaults.standard
        metric = defaults.string(forKey: Self.metricKey).flatMap(Metric.init) ?? .processor
        span = defaults.string(forKey: Self.spanKey).flatMap(HistorySpan.init) ?? .hour
    }
}

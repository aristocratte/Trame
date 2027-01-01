import ProxmoxKit
import SwiftUI

/// One measure over a period to choose.
struct HistoryBlock: View {
    let metric: Metric
    let trace: Reading<UsageTrace>
    /// What is said when nothing was measured.
    let silence: String
    /// Its last measure is about the present.
    let isLive: Bool
    /// The server is a copy that only holds some periods.
    let isRecorded: Bool
    @Binding var span: HistorySpan

    var body: some View {
        Block(title: metric.title) {
            content
                .frame(maxWidth: .infinity, minHeight: 250, maxHeight: .infinity)
                // What the lines are belongs with the title.
                .padding(.top, -8)
        } actions: {
            Segments(choices: HistorySpan.allCases.map { Choice($0, $0.title) }, selection: $span)
        }
    }

    @ViewBuilder private var content: some View {
        switch trace {
        case .pending: Color.clear
        case .ready(let trace) where trace.points.isEmpty:
            EmptyLine(symbol: "chart.xyaxis.line", text: silence)
        case .ready(let trace):
            let isLate = trace.span != span
            HistoryChart(metric: metric, trace: trace, isLive: isLive)
                // The delay is longer than an answer usually takes: only a slow one shows.
                .animation(Motion.state.delay(isLate ? 0.3 : 0)) { $0.opacity(isLate ? 0.4 : 1) }
        case .failed(let reason) where isRecorded:
            EmptyLine(symbol: "clock.arrow.trianglehead.counterclockwise.rotate.90", text: reason) {
                Button("Revenir à la dernière heure") { withAnimation(Motion.state) { span = .hour } }
                    .buttonStyle(.secondary)
            }
        case .failed(let reason): Explanation(text: reason).fixedSize()
        }
    }
}

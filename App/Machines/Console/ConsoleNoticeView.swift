import SwiftUI

/// The notice, in the middle of a screen that has nothing else to show.
struct ConsoleNoticeView: View {
    let notice: ConsoleNotice
    /// Over what the console was showing: on a surface of its own.
    var isAbove = false
    /// `nil` for a step that cannot be taken from here: it does not show.
    let deed: (ConsoleNotice.Step) -> ConsoleDeed?

    var body: some View {
        VStack(spacing: 16) {
            IconTile(symbol: notice.symbol, side: 44)
            VStack(spacing: 5) {
                Text(notice.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if let detail = notice.detail {
                    Text(detail)
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                        .textSelection(.enabled)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if let command = notice.command { CopyButton(text: command) }
            if notice.isWorking { WorkStrokes(share: nil).frame(width: 180) }
            let steps = notice.steps.compactMap { step in deed(step).map { (step: step, deed: $0) } }
            if !steps.isEmpty {
                HStack(spacing: 8) {
                    ForEach(steps, id: \.step) { step, deed in
                        DeedButton(deed: deed) {
                            if let symbol = step.symbol { Label(step.title, systemImage: symbol) } else { Text(step.title) }
                        }
                        .buttonStyle(ActionButtonStyle(kind: step == notice.steps.last ? .primary : .secondary))
                    }
                }
            }
        }
        .frame(maxWidth: 440)
        .fixedSize(horizontal: true, vertical: false)
        .padding(24)
        .background {
            if isAbove {
                RoundedRectangle(cornerRadius: Radius.block)
                    .fill(Theme.block)
                    .shadow(color: .black.opacity(0.35), radius: 22, y: 8)
            }
        }
    }
}

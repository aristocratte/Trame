import ProxmoxKit
import SwiftUI

/// All that a disk says of itself, what matters first.
struct DiskReportSheet: View {
    let link: any HostDisksLink
    let node: Node.ID
    let disk: HostDisk

    @State private var report: Reading<DiskReport> = .pending

    var body: some View {
        SheetFrame(title: disk.name, symbol: "internaldrive", width: 520) {
            StateText(text: disk.health.words.text, color: disk.health.words.color)
            ReadingView(reading: report) { report in
                let lines = report.lines
                if lines.isEmpty { Text("Ce disque ne dit rien de plus").font(.text).foregroundStyle(Theme.secondary) }
                VStack(spacing: 0) {
                    ForEach(lines) { line in
                        HStack(spacing: 12) {
                            Text(line.title).foregroundStyle(line.isKnown ? Theme.ink : Theme.secondary)
                            Spacer(minLength: 12)
                            Text(line.value).foregroundStyle(line.isFailing ? Theme.danger : Theme.ink).textSelection(.enabled)
                        }
                        .font(.text)
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(minHeight: 28)
                    }
                }
            }
        }
        .task {
            do throws(ProxmoxError) { report = .ready(try await link.report(on: disk.id, of: node)) } catch { report = .failed(error.explanation) }
        }
    }
}

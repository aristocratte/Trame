import ProxmoxKit
import SwiftUI

/// Who was turned away, from what, when and why. A line gives the rule that would let it in.
struct JournalBlock: View {
    /// Of the machine or of the host: whether anything is written down is set there.
    let desk: FirewallDesk
    /// In the order they are tried.
    let rules: [FirewallRule]
    let context: RuleContext
    /// Of the machines, by address: `192.168.1.120` is `home-lab`.
    let names: [String: String]
    let write: (RuleDraft) -> Void
    @State private var journal: Journal
    @State private var showsAll = false

    private static let few = 6

    init(desk: FirewallDesk, link: any ServerFirewallLink, rules: [FirewallRule], context: RuleContext, names: [String: String], write: @escaping (RuleDraft) -> Void) {
        (self.desk, self.rules, self.context, self.names, self.write) = (desk, rules, context, names, write)
        _journal = State(initialValue: Journal(of: desk.place, link: link))
    }

    var body: some View {
        let count = journal.lines.value?.count ?? 0
        Block(title: "Journal", detail: count == 0 ? nil : String(count)) {
            ReadingView(reading: journal.lines) { lines in
                if lines.isEmpty { emptiness } else { list(of: lines) }
            }
        }
        .task { await journal.follow() }
    }

    @ViewBuilder private var emptiness: some View {
        if desk.firewall.options[.incomingLog] == "nolog" {
            EmptyLine(symbol: "text.page", text: "Ce qui est refusé n’est pas noté") {
                Button("Le noter") { desk.binding(.incomingLog).wrappedValue = "info" }.buttonStyle(.secondary)
            }
        } else {
            EmptyLine(symbol: "text.page", text: "Rien n’a été refusé")
        }
    }

    private func list(of lines: [WallJournalLine]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(showsAll ? lines : Array(lines.prefix(Self.few))) { line in
                let isRefused = line.verdict != .accept
                let facts = [line.verdict.outcome, line.last.date.journalMoment, line.count > 1 ? "\(line.count) fois" : nil, line.reason(among: rules, with: context.groups ?? [], knowing: context.book)]
                ListRow(symbol: isRefused ? "xmark" : "checkmark", tint: line.verdict.color, title: line.sentence(naming: names), detail: facts.compactMap(\.self).joined(separator: "   ")) {
                    if isRefused {
                        Button(line.comesIn ? "Laisser entrer…" : "Laisser sortir…") { write(RuleDraft(line.remedy, isNew: true)) }.buttonStyle(.secondary)
                    }
                }
                .transition(.opacity)
            }
            if lines.count > Self.few {
                Button(showsAll ? "Montrer moins" : "Tout montrer") { withAnimation(Motion.layout) { showsAll.toggle() } }
                    .buttonStyle(.quiet)
                    .padding(.top, 6)
            }
        }
    }
}

nonisolated extension Date {
    /// `14:39:51`, or `30 déc., 14:39` for another day.
    fileprivate var journalMoment: String {
        Calendar.current.isDateInToday(self)
            ? formatted(.dateTime.hour().minute().second().locale(.french))
            : formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(.french))
    }
}

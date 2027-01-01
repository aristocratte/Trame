import AppKit
import ProxmoxKit
import SwiftUI

/// All that a host writes about itself, by service, by time and by word.
struct HostJournalBlock: View {
    let services: [HostService]
    @Binding var service: HostService.ID?

    @State private var desk: JournalDesk
    @State private var period = JournalPeriod.live
    @State private var day = Date.now
    @State private var text = ""

    init(host: Host, services: [HostService], service: Binding<HostService.ID?>) {
        self.services = services
        _service = service
        _desk = State(initialValue: JournalDesk(host.session, node: host.id))
    }

    private struct Wish: Hashable {
        let service: HostService.ID?
        let period: JournalPeriod
    }

    var body: some View {
        let shown = (desk.entries.value ?? []).filter { $0.line.matches(text) }
        Block(title: "Journal") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    TextEntry(title: "Chercher dans le journal", text: $text, prompt: "Chercher").frame(minWidth: 120, maxWidth: 260)
                    PickerField(title: "Service", selection: $service, choices: [Choice(nil, "Tous les services")] + services.map { Choice($0.id, $0.words.title) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }).frame(width: 210)
                    PickerField(title: "Période", selection: $period, choices: ([.live, .hour, .day, .week, .date(day)] as [JournalPeriod]).map { Choice($0, $0.title) }).frame(width: 150)
                    if case .date = period {
                        DatePicker("Jour", selection: $day, in: ...Date.now, displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.stepperField)
                            .padding(.leading, 6)
                            .frame(height: 30)
                            .background(Theme.control, in: .rect(cornerRadius: Radius.control))
                            .environment(\.locale, .french)
                            .onChange(of: day) { period = .date(day) }
                    }
                    Spacer(minLength: 0)
                    IconButton(symbol: "square.on.square", title: "Copier ce qui est affiché") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(shown.map(\.line.plain).joined(separator: "\n"), forType: .string)
                    }
                    .disabled(shown.isEmpty)
                }
                Group {
                    if case .failed(let reason) = desk.entries { Explanation(text: reason).padding(14) }
                    else if shown.isEmpty { EmptyLine(symbol: "text.alignleft", text: desk.entries.value == nil ? "Lecture…" : text.isEmpty ? "Rien d’écrit" : "Aucune ligne ne contient « \(text) »") }
                    // Once read, it opens at its end.
                    else { JournalText(entries: shown).id(Wish(service: service, period: period)) }
                }
                .frame(maxWidth: .infinity, minHeight: 420, maxHeight: 420)
                .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
            }
        }
        .task(id: Wish(service: service, period: period)) { await desk.read(service, period) }
    }
}

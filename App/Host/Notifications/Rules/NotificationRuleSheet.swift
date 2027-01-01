import ProxmoxKit
import SwiftUI

/// What goes where, chosen piece by piece, and said again as a sentence.
struct NotificationRuleSheet: View {
    let desk: NotificationsDesk
    let plan: NotificationPlan
    let hosts: [Node.ID]
    @State var draft: NotificationRuleDraft

    var body: some View {
        SheetFrame(title: draft.origin == nil ? "Nouvelle règle" : "Modifier la règle", symbol: "bell", confirmation: draft.origin == nil ? "Ajouter" : "Enregistrer", isReady: draft.isReady, width: 640) {
            send()
        } content: {
            Text(plan.sentence(for: draft.rule)).font(.blockTitle).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if let expression {
                Field(title: "Écrite en JSON dans Proxmox") { FileText(text: expression) }
            } else {
                Field(title: "Dire") { ToggleSet(choices: kinds.map { Choice($0, EventKind($0).plural.sentence) }, selection: values(of: "type", among: kinds)) }
                Field(title: "Gravité") { ToggleSet(choices: NotificationSeverity.allCases.map { Choice($0.rawValue, $0.title) }, selection: severities) }
            }
            Field(title: "À") { ToggleSet(choices: (plan.targets.map(\.id) + missing).map { id in Choice(id, plan.targets.first { $0.id == id }?.title ?? id) }, selection: $draft.rule.targets) }
            AdvancedFold {
                if expression == nil { conditions }
                Field(title: "Note") { TextEntry(title: "Note", text: $draft.rule.comment) }
            }
        }
    }

    @ViewBuilder private var conditions: some View {
        HoursField(hours: $draft.rule.hours)
        if hosts.count > 1 || draft.rule[field: "hostname"] != nil {
            let all = hosts + known("hostname").filter { !hosts.contains($0) }
            Field(title: "Sur") { ToggleSet(choices: all.map { Choice($0, $0) }, selection: values(of: "hostname", among: all)) }
        }
        let jobs = known("job-id")
        if !jobs.isEmpty {
            Field(title: "De ces sauvegardes planifiées") { ToggleSet(choices: jobs.map { Choice($0, plan.jobName($0)) }, selection: Binding { draft.rule[field: "job-id"] ?? [] } set: { draft.rule[field: "job-id"] = $0.isEmpty ? nil : $0 }) }
        }
        PatternsField(conditions: $draft.rule.conditions)
        AnswerRow(title: "Une seule condition suffit", symbol: "point.3.connected.trianglepath.dotted") { Switch(title: "Une seule condition suffit", isOn: $draft.rule.isAnyEnough) }
        AnswerRow(title: "Tout sauf cela", symbol: "circle.lefthalf.filled") { Switch(title: "Tout sauf cela", isOn: $draft.rule.isInverted) }
    }

    private var expression: String? { draft.rule.conditions.lazy.compactMap { if case .expression(let text) = $0 { text } else { nil } }.first }
    /// What can happen here, what a later version tells of, and what the rule already takes.
    private var kinds: [String] {
        let (usual, possible) = (EventKind.known.map(\.id), NotificationEvent.possible(among: hosts).map(\.type))
        let chosen = draft.rule[field: "type"] ?? []
        return usual.filter { possible.contains($0) || chosen.contains($0) } + Set(known("type") + chosen).subtracting(usual).sorted()
    }
    /// Those the rule still leads to, though they are gone.
    private var missing: [String] { draft.rule.targets.filter { id in !plan.targets.contains { $0.id == id } } }

    private func known(_ field: String) -> [String] { plan.values.filter { $0.field == field }.map(\.text) }

    /// All of them is no condition at all: what comes later is told too.
    private func values(of field: String, among all: [String]) -> Binding<[String]> {
        Binding { draft.rule[field: field] ?? all } set: { draft.rule[field: field] = Set(all).isSubset(of: $0) ? nil : $0 }
    }

    private var severities: Binding<[String]> {
        Binding { (draft.rule.severities ?? Set(NotificationSeverity.allCases)).map(\.rawValue) } set: { chosen in
            let severities = Set(chosen.compactMap(NotificationSeverity.init))
            draft.rule.severities = severities.count == NotificationSeverity.allCases.count ? nil : severities
        }
    }

    private func send() {
        let rule = draft.finished(among: plan)
        desk.ask(from: .rule(draft)) { [origin = draft.origin] parts throws(ProxmoxError) in
            if let origin { try await parts.notifications.change(origin, to: rule) } else { try await parts.notifications.add(rule) }
        }
    }
}

/// At any time, or some days from one hour to another.
private struct HoursField: View {
    @Binding var hours: String?

    var body: some View {
        Field(title: "Quand") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Segments(choices: [Choice(false, "À toute heure"), Choice(true, "À certaines heures")], selection: Binding { hours != nil } set: { hours = $0 ? "08:00-20:00" : nil })
                    if let read = hours.flatMap({ NotificationHours($0) }) {
                        entry("De", read.start) { NotificationHours(days: read.days, start: $0, end: read.end) }
                        entry("À", read.end) { NotificationHours(days: read.days, start: read.start, end: $0) }
                    }
                }
                if let read = hours.flatMap({ NotificationHours($0) }) {
                    ToggleSet(choices: Weekday.allCases.map { Choice(String($0.rawValue), String($0.name.prefix(3))) }, selection: Binding { read.days.map { String($0.rawValue) } } set: { chosen in
                        let days = Set(chosen.compactMap { Int($0).flatMap { Weekday(rawValue: $0) } })
                        if !days.isEmpty { hours = NotificationHours(days: days, start: read.start, end: read.end).text }
                    })
                } else if let hours {
                    TextEntry(title: "Heures", text: Binding { hours } set: { self.hours = $0 }, prompt: "mon..fri 8:00-18:00")
                }
            }
        }
    }

    private func entry(_ title: String, _ time: Rhythm.Time, _ change: @escaping (Rhythm.Time) -> NotificationHours) -> some View {
        HourEntry(title: title, time: time) { new in
            let changed = change(new)
            guard changed.start.minutes <= changed.end.minutes else { return false }
            hours = changed.text
            return true
        }
    }
}

/// `08:00`, typed. Red as long as it makes no sense there.
private struct HourEntry: View {
    let title: String
    let time: Rhythm.Time
    let set: (Rhythm.Time) -> Bool
    @State private var typed: String?
    @State private var isRefused = false

    var body: some View {
        HStack(spacing: 6) {
            Text(title.lowercased()).font(.text).foregroundStyle(Theme.secondary)
            TextEntry(title: title, text: Binding { typed ?? time.text } set: { type($0) }, isRefused: isRefused).frame(width: 66)
        }
    }

    private func type(_ text: String) {
        typed = text
        isRefused = TimeEntry.read(text).map { !set($0) } ?? true
    }
}

/// Conditions for whoever knows how to write them.
private struct PatternsField: View {
    @Binding var conditions: [NotificationRule.Condition]

    var body: some View {
        let places = conditions.indices.filter { if case .field(_, .pattern) = conditions[$0] { true } else { false } }
        PairsField(title: "Expressions régulières", addition: "Ajouter une expression", count: places.count) { conditions.append(.field("job-id", .pattern(""))) } remove: { conditions.remove(at: places[$0]) } row: { row in
            if conditions.indices.contains(places[row]), case .field(let name, .pattern(let pattern)) = conditions[places[row]] {
                PickerField(title: "Champ", selection: Binding { name } set: { conditions[places[row]] = .field($0, .pattern(pattern)) }, choices: [Choice("type", "Genre"), Choice("hostname", "Serveur"), Choice("job-id", "Sauvegarde planifiée")]).frame(width: 190)
                CheckedEntry(title: "Expression", text: Binding { pattern } set: { conditions[places[row]] = .field(name, .pattern($0)) }, prompt: "^backup-", check: NotificationRuleDraft.check(pattern: pattern))
            }
        }
    }
}

import ProxmoxKit
import SwiftUI

/// Makes accounts and groups of those of a directory. Before anything goes away, one sees what.
struct SyncSheet: View {
    let desk: AccountsDesk
    let realm: RealmDefinition

    @State private var sync: RealmSync
    /// What it would change, and with which options that was found out.
    @State private var trial: (sync: RealmSync, reading: Reading<RealmSyncReport>)?

    init(desk: AccountsDesk, realm: RealmDefinition) {
        (self.desk, self.realm) = (desk, realm)
        _sync = State(initialValue: realm.sync)
    }

    var body: some View {
        SheetFrame(title: "Synchroniser \(realm.id)", symbol: "arrow.trianglehead.2.clockwise", confirmation: "Synchroniser", isReady: obstacle == nil && (sync.removals.isEmpty || current?.value != nil), width: 560) {
            desk.synchronise(realm, sync)
        } content: {
            Field(title: "Quoi") { Segments(choices: [Choice(.both, "Personnes et groupes"), Choice(.users, "Personnes"), Choice(.groups, "Groupes")], selection: $sync.scope) }
            AnswerRow(title: "Les nouveaux peuvent entrer", symbol: "person.badge.plus") { Switch(title: "Les nouveaux peuvent entrer", isOn: $sync.enablesNew) }
            Field(title: "Retirer d’ici ce qui n’est plus dans l’annuaire") {
                ToggleSet(choices: [Choice("entry", "Comptes et groupes"), Choice("acl", "Accès donnés"), Choice("properties", "Noms et adresses")], selection: Binding {
                    sync.removals.map(\.rawValue)
                } set: { sync.removals = Set($0.compactMap(RealmSync.Removal.init)) })
            }
            Field(title: "Ce qui changera") {
                switch current {
                case nil: Button("Voir d’abord") { look() }.buttonStyle(.secondary)
                case .pending: ProgressView().controlSize(.small).frame(minHeight: 30)
                case .failed(let reason): Explanation(text: reason)
                case .ready(let report): SyncReportView(report: report)
                }
            }
            if let obstacle { Explanation(text: obstacle) }
        }
    }

    /// `nil` once the options have changed: it would be about something else.
    private var current: Reading<RealmSyncReport>? { trial.flatMap { $0.sync == sync ? $0.reading : nil } }

    /// Somebody the server needs may be among those who go.
    private var obstacle: String? {
        let gone = current?.value?.removed.compactMap { holder -> AccountsChange? in
            switch holder {
            case .user(let name): desk.accounts.value?.users.first { $0.id.description == name }.map { .remove($0.id) }
            case .group(let name): .removeGroup(name)
            case .token: nil
            }
        }
        return gone.flatMap { desk.obstacle(to: $0) }
    }

    private func look() {
        let sync = sync
        trial = (sync, .pending)
        Task {
            do throws(ProxmoxError) { trial = (sync, .ready(try await desk.report(of: realm.id, sync, isTrial: true))) } catch { trial = (sync, .failed(error.explanation)) }
        }
    }
}

private struct SyncReportView: View {
    let report: RealmSyncReport

    var body: some View {
        if report.isEmpty {
            Text("Rien").font(.text).foregroundStyle(Theme.secondary)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                line("Arrivent", report.added, Theme.good)
                line("Mis à jour", report.updated, Theme.secondary)
                line("Partent", report.removed, Theme.danger)
            }
        }
    }

    @ViewBuilder private func line(_ title: String, _ holders: [AccessHolder], _ color: Color) -> some View {
        if !holders.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(title) \(holders.count)").font(.label).foregroundStyle(color).frame(width: 96, alignment: .leading)
                Text(holders.map(\.name).joined(separator: ", ")).font(.text).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

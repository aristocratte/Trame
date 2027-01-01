import ProxmoxKit
import SwiftUI

/// The packages of a host: those that can be updated, what for, and where they come from.
struct UpdatesPage: View {
    let host: Host
    @State private var desk: UpdatesDesk

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: UpdatesDesk.desk(for: host))
    }

    var body: some View {
        if let shell = desk.installation { InstallationPage(host: host, desk: desk, shell: shell) } else { UpdatesOverview(host: host, desk: desk) }
    }
}

private struct UpdatesOverview: View {
    let host: Host
    let desk: UpdatesDesk
    @State private var subject = UpdateNews.Subject.all

    private struct Wish: Hashable {
        let updates: [PackageUpdate]
        let isBusy: Bool
    }

    var body: some View {
        let news = desk.news
        let trouble = desk.sources.value.flatMap { SourceTrouble(in: $0, hasSubscription: desk.hasSubscription) }
        HostFrame(section: .updates, host: host, state: desk.work.map { ("\($0)…", Theme.accent) }) {
            if case .awaited = news.restart { RestartButton(host: host) { desk.restart() } }
            Button { desk.search() } label: { Label("Rechercher", systemImage: "arrow.clockwise") }.buttonStyle(.secondary).disabled(desk.work != nil)
            if !news.families.isEmpty {
                Button { desk.install() } label: { Label("Installer", systemImage: "arrow.down.to.line") }
                    // The one thing to press is to settle what is in the way.
                    .buttonStyle(ActionButtonStyle(kind: trouble == nil ? .primary : .secondary))
                    .disabled(desk.work != nil)
            }
        } blocks: {
            if let refusal = desk.refusal { RefusalNotice(reason: refusal) { desk.refusal = nil } }
            if let trouble { SourceTroubleBlock(desk: desk, trouble: trouble).disabled(desk.work != nil) }
            // One that does not answer says it once.
            ReadingView(reading: desk.families) { families in
                UpdateFigures(news: news, lastSearch: desk.lastSearch, inspection: desk.inspection, subject: $subject)
                if families.isEmpty {
                    Block(title: "Paquets") { EmptyLine(symbol: "checkmark.circle", text: "Tout est à jour") }
                } else {
                    UpdateList(desk: desk, families: news.families(about: subject))
                }
                SourcesBlock(desk: desk).disabled(desk.work != nil)
                ReadingView(reading: desk.software) { VersionsBlock(software: $0) }
            }
        }
        .task { await desk.load() }
        .task(id: Wish(updates: news.families.map(\.lead), isBusy: desk.work != nil)) { await desk.readChangelogs() }
    }
}

/// The server has to start again to run what has been installed.
private struct RestartButton: View {
    let host: Host
    let restart: () -> Void

    var body: some View {
        if let node = host.snapshot.nodes.first(where: { $0.id == host.id }) {
            let question = HostCommand.restart.question(about: node, with: host.snapshot.machines.filter { $0.node == node.id && $0.state != .template })
            ConfirmButton(question: question.text, consequence: question.consequence, confirmation: HostCommand.restart.title, perform: restart) { Label("Redémarrer…", systemImage: HostCommand.restart.symbol) }
                .buttonStyle(.secondary)
        }
    }
}

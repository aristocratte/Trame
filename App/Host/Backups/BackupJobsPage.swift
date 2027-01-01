import ProxmoxKit
import SwiftUI

/// The backups that are made without being asked for: which machines have some, and the jobs that make them.
struct BackupJobsPage: View {
    let host: Host

    @State private var desk: BackupJobsDesk
    @State private var sheet: JobSheet.Subject?

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: BackupJobsDesk(host.session))
    }

    var body: some View {
        HostFrame(section: .backups, host: host, isAboutOne: false) {
            if desk.content.value?.jobs.isEmpty == false {
                Button { sheet = .new } label: { Label("Planifier", systemImage: "plus") }.buttonStyle(.primary)
            }
        } blocks: {
            if let refusal = desk.refusal { RefusalNotice(reason: refusal) { desk.refusal = nil } }
            ReadingView(reading: desk.content) { content in
                if content.jobs.isEmpty {
                    Block(title: "Planifiées") {
                        EmptyLine(symbol: "moon.zzz", text: storages.isEmpty ? "Aucun stockage n’accepte de sauvegardes" : "Rien n’est sauvegardé tout seul") {
                            Button("Tout sauvegarder chaque nuit") { sheet = .new }.buttonStyle(.primary).disabled(storages.isEmpty)
                        }
                    }
                } else {
                    Block(title: "Planifiées", detail: String(content.jobs.count)) {
                        VStack(spacing: 2) { ForEach(content.jobs) { row($0) } }
                    }
                }
                coverage(content)
            }
        }
        .sheet(item: $sheet) { JobSheet(host: host, desk: desk, subject: $0) }
        // Again once a backup has ended.
        .task(id: host.session.endedJobs) { await desk.load() }
    }

    private var machines: [Machine] { host.snapshot.machines.filter { $0.state != .template } }
    private var storages: [Storage] { host.snapshot.storages.filter { $0.accepts.contains(.backup) && $0.usage != nil } }

    private func row(_ job: BackupJob) -> some View {
        let facts = [job.subjects(among: machines), "sur \(job.place)", job.retention?.words, job.isOn ? job.nextRun.map { "prochaine \($0.dayAndTime)" } : nil, job.comment]
        return ListRow(
            symbol: "calendar.badge.clock", tint: job.isOn ? Theme.good : nil, title: job.rhythm, detail: facts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "   ")
        ) {
            Button("Lancer") { desk.run(job) }.buttonStyle(.secondary).help("Maintenant, sans attendre son heure")
            IconButton(symbol: "slider.horizontal.3", title: "Modifier") { sheet = .change(job) }
            Switch(title: "Active", isOn: Binding { job.isOn } set: { isOn in
                var new = job
                new.isOn = isOn
                desk.ask { [new] link throws(ProxmoxError) in try await link.change(job, to: new) }
            })
            JobMenu(desk: desk, job: job)
        }
    }

    /// Each machine, and whether somebody could get it back.
    private func coverage(_ content: BackupJobsDesk.Content) -> some View {
        Block(title: "Machines", detail: String(machines.count)) {
            VStack(spacing: 2) {
                ForEach(machines) { machine in
                    let next = content.jobs.filter { $0.isOn && $0.takes(machine, from: content.pools) }.compactMap(\.nextRun).min()
                    let latest = content.latest[machine.id]
                    ListRow(
                        symbol: machine.symbol, tint: next == nil ? Theme.warning : Theme.good, title: machine.name,
                        detail: latest.map { "Dernière \($0.createdAt.map { "le \($0.precise)" } ?? ""), \(Amount.text($0.size))" } ?? "Jamais sauvegardée"
                    ) {
                        Text(next.map { "Prochaine \($0.dayAndTime)" } ?? "Rien de planifié")
                            .font(.text)
                            .monospacedDigit()
                            .foregroundStyle(next == nil ? Theme.warning : Theme.secondary)
                    }
                }
            }
        }
    }
}

nonisolated extension Date {
    /// `jeu. 31 déc. à 02:30`
    var dayAndTime: String {
        "\(formatted(.dateTime.weekday().day().month().locale(.french))) à \(formatted(.dateTime.hour().minute().locale(.french)))"
    }
}

private struct JobMenu: View {
    let desk: BackupJobsDesk
    let job: BackupJob
    @State private var isAsking = false

    var body: some View {
        IconMenu(title: "Autres actions") {
            CommandItem(title: "Dupliquer", symbol: "plus.square.on.square") { desk.ask { [job] link throws(ProxmoxError) in try await link.add(job.copy()) } }
            CommandItem(title: "Supprimer…", symbol: "trash") { isAsking = true }
        }
        .popover(isPresented: $isAsking, arrowEdge: .bottom) {
            Confirmation(question: "Ne plus faire ces sauvegardes\u{00A0}?", consequence: "Celles qui sont déjà faites restent.", confirmation: "Supprimer") {
                desk.ask { [job] link throws(ProxmoxError) in try await link.remove(job) }
            }
        }
    }
}

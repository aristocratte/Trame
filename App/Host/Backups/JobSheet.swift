import ProxmoxKit
import SwiftUI

/// Everything about one scheduled backup, filled in for every machine, every night.
struct JobSheet: View {
    enum Subject: Identifiable {
        case new
        case change(BackupJob)

        var id: String {
            switch self {
            case .new: "new"
            case .change(let job): job.id
            }
        }
    }

    let host: Host
    let desk: BackupJobsDesk
    let subject: Subject

    @State private var job: BackupJob
    @State private var retention: Retention
    @State private var dates: [Date] = []
    @State private var flaw: String?

    init(host: Host, desk: BackupJobsDesk, subject: Subject) {
        (self.host, self.desk, self.subject) = (host, desk, subject)
        let roomiest = Self.storages(of: host).max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) }
        var job = BackupJob(machines: .all(except: []), destination: .storage(roomiest?.name ?? ""), schedule: "02:30")
        job.retention = BackupWeight(of: host.snapshot.machines, latest: desk.content.value?.latest ?? [:], on: roomiest).proposal
        job.notes = "{{guestname}}"
        job.catchesUp = true
        if case .change(let known) = subject { job = known }
        _job = State(initialValue: job)
        _retention = State(initialValue: job.retention ?? Retention())
    }

    private static func storages(of host: Host) -> [Storage] { host.snapshot.storages.filter { $0.accepts.contains(.backup) && $0.usage != nil } }

    var body: some View {
        SheetFrame(title: isNew ? "Planifier une sauvegarde" : "Sauvegarde planifiée", symbol: "calendar.badge.clock", confirmation: isNew ? "Planifier" : "Enregistrer", isReady: isReady, width: 660) {
            send()
        } content: {
            Field(title: "Quand") { RhythmField(schedule: $job.schedule, dates: dates, flaw: flaw) }
            Field(title: "Machines") { JobMachinesField(selection: $job.machines, machines: machines, pools: desk.content.value?.pools ?? []) }
            Field(title: "Où") {
                if case .folder(let path) = job.destination {
                    Text(path).font(.text).foregroundStyle(Theme.ink)
                } else {
                    StorageCards(storages: Self.storages(of: host), selection: Binding { job.place } set: { job.destination = .storage($0) })
                }
            }
            Field(title: "Garder, pour chaque machine") { RetentionField(retention: $retention, schedule: job.schedule, weight: weight) }
            Field(title: "Pendant la copie, la machine") {
                HStack(spacing: 10) {
                    ForEach(BackupOptions.Mode.allCases, id: \.self) { mode in
                        ChoiceCard(title: mode.title, isSelected: job.mode == mode) { job.mode = mode } picture: { BackupModePicture(mode: mode, kind: .virtualMachine) }
                            .help(mode.help(for: .virtualMachine))
                    }
                }
            }
            AdvancedFold { JobFineOptions(job: $job, nodes: host.snapshot.nodes.map(\.id)) }
        }
        .task(id: job.schedule) { await check() }
    }

    private var isNew: Bool { if case .new = subject { true } else { false } }
    private var machines: [Machine] { host.snapshot.machines.filter { $0.state != .template } }

    /// Of the machines it takes, where it puts them.
    private var weight: BackupWeight {
        BackupWeight(
            of: machines.filter { job.takes($0, from: desk.content.value?.pools ?? []) }, latest: desk.content.value?.latest ?? [:],
            on: Self.storages(of: host).first { $0.name == job.place }
        )
    }

    private var isReady: Bool {
        if flaw != nil || job.place.isEmpty { return false }
        return if case .only(let ids) = job.machines { !ids.isEmpty } else { true }
    }

    /// The server knows best when a schedule comes round.
    private func check() async {
        guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
        do throws(ProxmoxError) { (dates, flaw) = (try await host.link.backupJobs.dates(of: job.schedule, count: 3), nil) } catch .cancelled { return } catch {
            (dates, flaw) = ([], "Proxmox ne comprend pas cet horaire")
        }
    }

    private func send() {
        var new = job
        new.retention = retention
        let subject = subject
        desk.ask { [new] link throws(ProxmoxError) in
            if case .change(let known) = subject { try await link.change(known, to: new) } else { try await link.add(new) }
        }
    }
}

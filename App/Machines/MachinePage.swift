import ProxmoxKit
import SwiftUI

nonisolated enum MachineTab: String, CaseIterable {
    case summary, console, hardware, options, snapshots, backups, firewall, access, tasks

    var title: String {
        switch self {
        case .summary: "Résumé"
        case .console: "Console"
        case .hardware: "Matériel"
        case .options: "Options"
        case .snapshots: "Instantanés"
        case .backups: "Sauvegardes"
        case .firewall: "Pare-feu"
        case .access: "Accès"
        case .tasks: "Tâches"
        }
    }

    var symbol: String {
        switch self {
        case .summary: "square.grid.2x2"
        case .console: "terminal"
        case .hardware: "cpu"
        case .options: "slider.horizontal.3"
        case .snapshots: "camera"
        case .backups: "archivebox"
        case .firewall: "shield"
        case .access: "person.2"
        case .tasks: "list.bullet"
        }
    }
}

/// Everything about one machine, and everything that can be done to it.
struct MachinePage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    @State private var position = ScrollPosition(edge: .top)
    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight

    private struct Version: Hashable {
        let machine: Machine.ID
        let endedJobs: Int?
        let isOn: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MachineHeader(session: session, snapshot: snapshot, machine: machine)
                .padding(.bottom, 10)
            if navigator.tab == .console {
                // All the height is for the machine itself.
                refusal.padding([.horizontal, .bottom], Spacing.page)
                ConsolePage(session: session, machine: machine, file: file)
            } else {
                scrolled
            }
        }
        .overlay(alignment: .bottom) { ChangesBar(session: session, machine: machine, file: file) }
        .environment(file)
        .task(id: Version(machine: machine.id, endedJobs: session.endedJobs[machine.id], isOn: machine.load != nil)) {
            await file.load(machine, from: session)
        }
    }

    private var scrolled: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.block) {
                    refusal
                    page
                        .id(navigator.tab)
                        .transition(.opacity)
                }
                .padding(.horizontal, Spacing.page)
                // Room for the changes that float above the page.
                .padding(.bottom, 84)
            }
            .scrollIndicators(.never)
            .scrollPosition($position)
            // Each section starts at its top, unless the search leads further down.
            .onChange(of: navigator.tab) { if spotlight.entry == nil { position.scrollTo(edge: .top) } }
            .onChange(of: spotlight.entry) { _, entry in
                guard let entry else { return }
                withAnimation(Motion.layout) { proxy.scrollTo(entry, anchor: .center) }
            }
        }
    }

    @ViewBuilder private var refusal: some View {
        if let job = session.jobs[machine.id], let failure = job.failure {
            RefusalNotice(reason: "\(job.action.title)\u{00A0}: \(failure)") { session.dismissFailure(of: machine.id) }
        }
    }

    @ViewBuilder private var page: some View {
        switch navigator.tab {
        case .summary: MachineSummary(session: session, snapshot: snapshot, machine: machine, file: file)
        case .console: EmptyView()
        case .hardware: HardwarePage(session: session, snapshot: snapshot, machine: machine, file: file)
        case .options: OptionsPage(session: session, snapshot: snapshot, machine: machine, file: file)
        case .snapshots: SnapshotsPage(session: session, machine: machine, file: file)
        case .backups: BackupsPage(session: session, machine: machine, file: file)
        case .firewall: FirewallPage(session: session, machine: machine, file: file)
        case .access: AccessPage(session: session, machine: machine)
        case .tasks: MachineTasksPage(session: session, machine: machine, file: file, opened: navigator.task)
        }
    }
}

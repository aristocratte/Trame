import ProxmoxKit
import SwiftUI

/// The page of one section of the server. When there are several hosts, the one it is about is chosen in its header.
struct HostPage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let section: HostSection

    /// Stays the same from one section to the next.
    @AppStorage("host") private var chosen = ""

    var body: some View {
        let host = Host(session: session, snapshot: snapshot, chosen: $chosen)
        Group {
            switch section {
            case .console: HostConsolePage(host: host)
            case .network: NetworkPage(host: host)
            case .disks: HostDisksPage(host: host)
            case .backups: BackupJobsPage(host: host)
            case .firewall: ServerFirewallPage(host: host)
            case .accounts: AccountsPage(host: host)
            case .notifications: NotificationsPage(host: host)
            case .updates: UpdatesPage(host: host)
            case .system: SystemPage(host: host)
            }
        }
        // What was read or half typed belongs to one page of one host.
        .id([section.rawValue, host.id])
    }
}

/// What a page about the server works on.
struct Host {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    fileprivate(set) var chosen: Binding<String>

    init(session: ServerSession, snapshot: ClusterSnapshot, chosen: Binding<String> = .constant("")) {
        (self.session, self.snapshot, self.chosen) = (session, snapshot, chosen)
    }

    /// The host itself, for what belongs to one. The rest belongs to all of them: accounts, scheduled backups…
    var id: Node.ID { (snapshot.nodes.first { $0.id == chosen.wrappedValue } ?? snapshot.nodes.first)?.id ?? "" }

    /// Each part of the server answers for itself.
    var link: ServerParts { session.link.parts }
}

/// The header and the blocks of a page about the server.
struct HostFrame<Commands: View, Blocks: View>: View {
    let section: HostSection
    let host: Host
    /// Whether the page is about one host rather than all of them.
    var isAboutOne = true
    var state: (text: String, color: Color)?
    var facts: [String] = []
    /// What can be done there, at the right of the title. One of them at most is `.primary`.
    @ViewBuilder let commands: Commands
    @ViewBuilder let blocks: Blocks

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HostHeader(section: section, host: host, isAboutOne: isAboutOne, state: state, facts: facts) { commands }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.block) { blocks }
                    .padding(.horizontal, Spacing.page)
                    .padding(.top, 14)
                    // Room for what may float above the page.
                    .padding(.bottom, 84)
            }
            .scrollIndicators(.never)
        }
    }
}

struct HostHeader<Commands: View>: View {
    let section: HostSection
    let host: Host
    var isAboutOne = true
    var state: (text: String, color: Color)?
    var facts: [String] = []
    @ViewBuilder let commands: Commands

    var body: some View {
        PageHeader(title: section.title, state: state, facts: facts.isEmpty ? [host.session.name] : facts) {
            IconTile(symbol: section.symbol, side: 42)
        } commands: {
            if isAboutOne, host.snapshot.nodes.count > 1 {
                PickerField(title: "Serveur", selection: Binding { host.id } set: { host.chosen.wrappedValue = $0 }, choices: host.snapshot.nodes.map { Choice($0.id, $0.id) })
                    .frame(width: 148)
            }
            commands
        }
    }
}

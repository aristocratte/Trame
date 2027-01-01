import ProxmoxKit
import SwiftUI

/// The system of a host: what runs on it and what it says first, then what is set once.
struct SystemPage: View {
    let host: Host
    @State private var services: SystemDesk<[HostService]>
    /// The one whose journal is shown, `nil` for all of them.
    @State private var service: HostService.ID?
    @State private var refusal: String?

    init(host: Host) {
        self.host = host
        _services = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.services(of: node) })
    }

    private static let journal = "journal"

    var body: some View {
        ScrollViewReader { proxy in
            HostFrame(section: .system, host: host, state: state) {
                if let node = host.snapshot.nodes.first(where: { $0.id == host.id }) { HostCommands(session: host.session, snapshot: host.snapshot, node: node, refusal: $refusal) }
            } blocks: {
                if let refusal { RefusalNotice(reason: refusal) { self.refusal = nil } }
                ServicesBlock(desk: services, count: host.snapshot.nodes.count) { id in
                    service = id
                    withAnimation(Motion.layout) { proxy.scrollTo(Self.journal, anchor: .top) }
                }
                HostJournalBlock(host: host, services: services.reading.value ?? [], service: $service).id(Self.journal)
                NamesBlock(host: host)
                HostsBlock(host: host)
                ClockBlock(host: host)
                CertificateBlock(host: host)
                HostStartupBlock(host: host)
                ServerOptionsBlock(host: host)
                SubscriptionBlock(host: host)
            }
        }
    }

    private var state: (text: String, color: Color)? {
        guard let services = services.reading.value else { return nil }
        let (failed, missing) = (services.count { $0.state == .failed }, services.count { $0.isMissing && !$0.isNeedless(among: host.snapshot.nodes.count) })
        if failed > 0 { return (failed == 1 ? "1 service en panne" : "\(failed) services en panne", Theme.danger) }
        return missing == 0 ? ("Tout tourne", Theme.good) : (missing == 1 ? "1 service à l’arrêt" : "\(missing) services à l’arrêt", Theme.warning)
    }
}

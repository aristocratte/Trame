import ProxmoxKit
import SwiftUI

/// What the server tells, and to whom.
struct NotificationsPage: View {
    let host: Host

    @State private var desk: NotificationsDesk

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: NotificationsDesk(host.session))
    }

    var body: some View {
        let hosts = host.snapshot.nodes.map(\.id)
        HostFrame(section: .notifications, host: host, isAboutOne: false) {
            if let first = desk.content.value?.plan.channels.first {
                Button { desk.sheet = .target(TargetDraft(new: first)) } label: { Label("Nouvelle destination", systemImage: "plus") }.buttonStyle(.primary)
            }
        } blocks: {
            if let refusal = desk.refusal {
                RefusalNotice(reason: refusal.reason, correct: refusal.sheet.map { sheet in { (desk.sheet, desk.refusal) = (sheet, nil) } }) { desk.refusal = nil }
            }
            ReadingView(reading: desk.content) { content in
                TargetsBlock(desk: desk, content: content)
                NotificationRulesBlock(desk: desk, content: content, hosts: hosts)
            }
            // A server that does not answer says so once.
            if desk.content.value != nil || desk.metrics.value != nil { ReadingView(reading: desk.metrics) { MetricsBlock(desk: desk, servers: $0) } }
        }
        .sheet(item: $desk.sheet) { sheet in
            if let content = desk.content.value {
                switch sheet {
                case .target(let draft): TargetSheet(desk: desk, content: content, draft: draft)
                case .rule(let draft): NotificationRuleSheet(desk: desk, plan: content.plan, hosts: hosts, draft: draft)
                case .metrics(let draft): MetricSheet(desk: desk, taken: desk.metrics.value?.map(\.id) ?? [], draft: draft)
                }
            }
        }
        .task { await desk.load() }
    }
}

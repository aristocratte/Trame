import ProxmoxKit
import SwiftUI

/// What runs in the background of a host, in the words of what it is for. Nothing stops before what will be lost has been said.
struct ServicesBlock: View {
    let desk: SystemDesk<[HostService]>
    /// How many servers there are.
    let count: Int
    let showJournal: (HostService.ID) -> Void
    @State private var stopping: HostService?

    var body: some View {
        DeskBlock(title: "Services", desk: desk) { services in
            OptionGrid(minimum: 340) { ForEach(services.byConcern(among: count)) { row($0) } }
        } actions: { _ in EmptyView() }
    }

    private func row(_ service: HostService) -> some View {
        let isNeedless = service.isNeedless(among: count)
        return ListRow(symbol: service.words.symbol, tint: isNeedless ? nil : service.status.color, title: service.words.title, detail: "\(service.id)   \(isNeedless ? "Inutile à un serveur seul" : service.status.text)") {
            if service.state == .failed { Button("Relancer") { give(.restart, to: service) }.buttonStyle(.secondary) }
            IconMenu(title: "Autres actions") {
                CommandItem(title: "Voir son journal", symbol: "text.alignleft") { showJournal(service.id) }
                Divider()
                if service.isRunning {
                    // Those that hold the door open start anew without letting go of anyone.
                    CommandItem(title: "Redémarrer", symbol: "arrow.clockwise") { give(service.isEssential ? .reload : .restart, to: service) }
                    CommandItem(title: "Arrêter…", symbol: "stop", obstacle: service.isEssential ? "Trame et l’interface web passent par lui" : nil) { stopping = service }
                } else {
                    CommandItem(title: "Démarrer", symbol: "play") { give(.start, to: service) }
                }
            }
            .popover(isPresented: Binding { stopping?.id == service.id } set: { if !$0 { stopping = nil } }, arrowEdge: .bottom) {
                Confirmation(question: "Arrêter \(service.id)\u{00A0}?", consequence: service.words.loss, confirmation: "Arrêter") { give(.stop, to: service) }
            }
        }
        .disabled(desk.work != nil)
    }

    private func give(_ order: ServiceOrder, to service: HostService) {
        let title = switch order {
        case .start: "Démarrage \(service.id.withDe)"
        case .stop: "Arrêt \(service.id.withDe)"
        case .restart, .reload: "Redémarrage \(service.id.withDe)"
        }
        desk.follow(title) { link, node throws(ProxmoxError) in try await link.give(order, to: service.id, on: node) }
    }
}

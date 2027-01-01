import ProxmoxKit
import SwiftUI

/// What can be done to a host as a whole, in the header of its page. One press never turns anything off.
struct HostCommands: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let node: Node
    /// Why Proxmox would not.
    @Binding var refusal: String?

    @State private var asked: HostCommand?

    var body: some View {
        IconMenu(title: "Actions sur \(node.id)") {
            ForEach(HostCommand.allCases) { command in
                CommandItem(title: "\(command.title)…", symbol: command.symbol, obstacle: command.obstacle(on: node, with: machines)) { asked = command }
            }
            let asleep = snapshot.nodes.filter { !$0.isOnline }
            if !asleep.isEmpty {
                Divider()
                ForEach(asleep) { other in
                    CommandItem(title: "Réveiller \(other.id)", symbol: "sunrise") { run { link throws(ProxmoxError) in try await link.wake(other.id) } }
                }
            }
        }
        .popover(item: $asked, arrowEdge: .bottom) { command in
            let question = command.question(about: node, with: machines)
            Confirmation(question: question.text, consequence: question.consequence, confirmation: command.title) { perform(command) }
        }
    }

    private var machines: [Machine] { snapshot.machines.filter { $0.node == node.id && $0.state != .template } }

    private func perform(_ command: HostCommand) {
        let (node, concerned) = (node.id, command.concerned(among: machines).map(\.id))
        run { link throws(ProxmoxError) in
            switch command {
            case .startMachines: _ = try await link.start(concerned, on: node)
            case .shutDownMachines: _ = try await link.shutDown(concerned, on: node, cuttingPower: true)
            case .restart: try await link.restart(node)
            case .shutDown: try await link.shutDown(node)
            }
        }
    }

    private func run(_ request: @escaping (any HostOverviewLink) async throws(ProxmoxError) -> Void) {
        refusal = nil
        Task {
            do throws(ProxmoxError) { try await request(session.link.parts.overview) } catch { withAnimation(Motion.state) { refusal = error.explanation } }
            await session.refresh()
        }
    }
}

nonisolated enum HostCommand: CaseIterable, Identifiable {
    case startMachines, shutDownMachines, restart, shutDown

    var id: Self { self }

    var title: String {
        switch self {
        case .startMachines: "Démarrer toutes les machines"
        case .shutDownMachines: "Éteindre toutes les machines"
        case .restart: "Redémarrer le serveur"
        case .shutDown: "Éteindre le serveur"
        }
    }

    var symbol: String {
        switch self {
        case .startMachines: "play.fill"
        case .shutDownMachines: "stop.fill"
        case .restart: "arrow.clockwise"
        case .shutDown: "power"
        }
    }

    /// The machines it changes.
    func concerned(among machines: [Machine]) -> [Machine] { machines.filter { ($0.load == nil) == (self == .startMachines) } }

    /// Why it makes no sense now, `nil` when it does.
    func obstacle(on node: Node, with machines: [Machine]) -> String? {
        if !node.isOnline { return "Le serveur ne répond pas" }
        switch self {
        case .startMachines: return concerned(among: machines).isEmpty ? "Elles sont toutes allumées" : nil
        case .shutDownMachines: return concerned(among: machines).isEmpty ? "Aucune n’est allumée" : nil
        case .restart, .shutDown: return nil
        }
    }

    func question(about node: Node, with machines: [Machine]) -> (text: String, consequence: String) {
        let names = concerned(among: machines).map(\.name).joined(separator: ", ")
        let first = names.isEmpty ? "" : "\(names)\u{00A0}: ces machines s’éteignent d’abord. "
        return switch self {
        case .startMachines: ("Démarrer toutes les machines\u{00A0}?", names)
        case .shutDownMachines: ("Éteindre toutes les machines\u{00A0}?", "\(names). Au bout de trois minutes, celles qui ne répondent pas sont arrêtées de force.")
        case .restart: ("Redémarrer \(node.id)\u{00A0}?", "\(first)Le serveur ne répondra plus pendant quelques minutes. Seules les machines réglées sur « Démarrer avec le serveur » reviendront d’elles-mêmes.")
        case .shutDown: ("Éteindre \(node.id)\u{00A0}?", "\(first)Personne ne pourra le rallumer à distance\u{00A0}: il faudra appuyer sur son bouton.")
        }
    }
}

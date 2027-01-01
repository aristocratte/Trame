import ProxmoxKit
import SwiftUI

/// What has to be settled before Proxmox accepts a command.
nonisolated enum Obstacle: Hashable {
    case isOn
    case isProtected
    /// A template cannot have any.
    case hasSnapshots(Int)
    /// A container that runs is only copied from a snapshot.
    case needsSnapshot

    /// `snapshots` is how many it has, `nil` as long as nobody knows.
    static func before(_ command: MachineCommand, for machine: Machine, set configuration: Configuration, holding snapshots: Int?) -> [Obstacle] {
        let isOn = machine.load != nil
        return switch command {
        case .delete: (configuration[.isProtected] ? [.isProtected] : []) + (isOn ? [.isOn] : [])
        case .convertToTemplate: (isOn ? [.isOn] : []) + (snapshots.flatMap { $0 > 0 ? [.hasSnapshots($0)] : nil } ?? [])
        case .clone where machine.kind == .container && isOn && snapshots == 0: [.needsSnapshot]
        default: []
        }
    }
}

/// What stands in the way, each with the button that settles it.
struct ObstacleList: View {
    let obstacles: [Obstacle]
    let target: CommandTarget
    /// Closes whatever shows this list, to go somewhere else.
    let leave: () -> Void

    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight

    var body: some View {
        VStack(spacing: 2) {
            ForEach(obstacles, id: \.self) { obstacle in
                switch obstacle {
                case .isOn: PowerObstacle(target: target)
                case .isProtected:
                    row("lock", "Elle est protégée", "Ses options empêchent la suppression") {
                        Button("Voir le réglage") {
                            leave()
                            navigator.show(Setting.isProtected.id, of: target.machine.id, on: .options, under: spotlight)
                        }
                    }
                case .hasSnapshots(let count):
                    row("camera", count == 1 ? "Elle a un instantané" : "Elle a \(count) instantanés", "Un modèle n’en garde pas") {
                        Button(count == 1 ? "Voir l’instantané" : "Voir les instantanés", action: showSnapshots)
                    }
                case .needsSnapshot:
                    row("camera", "Il faut un instantané", "Le conteneur est en marche") {
                        Button("Voir les instantanés", action: showSnapshots)
                    }
                }
            }
        }
        .buttonStyle(.secondary)
    }

    private func row(_ symbol: String, _ title: String, _ detail: String, @ViewBuilder way: () -> some View) -> some View {
        ListRow(symbol: symbol, tint: Theme.warning, title: title, detail: detail, actions: way)
    }

    private func showSnapshots() {
        leave()
        navigator.open(.machine(target.machine.id), tab: .snapshots)
    }
}

/// Goes away by itself once the machine is off.
private struct PowerObstacle: View {
    let target: CommandTarget

    var body: some View {
        // A paused system cannot hear that it has to stop.
        let command = if case .paused = target.machine.state { MachineCommand.stop } else { MachineCommand.shutdown }
        ListRow(
            symbol: "power", tint: Theme.warning, title: target.situation.isShuttingDown ? "Extinction…" : "Elle est allumée",
            detail: "Proxmox demande qu’elle soit éteinte"
        ) {
            Button(command.title) { target.launch(.power(command == .stop ? .stop : .shutdown)) }
                .disabled(!target.situation.allows(command))
        }
    }
}

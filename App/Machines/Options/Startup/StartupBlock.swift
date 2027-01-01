import ProxmoxKit
import SwiftUI

/// When the machine starts and stops with its server, and what it starts from.
struct StartupBlock: View, OptionHolder {
    let kind: Machine.Kind
    let file: MachineFile

    private static let start = OptionEntry(.startsAtBoot, "Démarrer avec le serveur", "power", keywords: "onboot autostart start at boot automatique allumage")
    private static let order = OptionEntry(.startupOrder, "Ordre de démarrage", "list.number", keywords: "startup order rang priorité arrêt")
    private static let pause = OptionEntry(.startupDelay, "Pause avant la suivante", "timer", keywords: "startup delay up attente délai")
    private static let shutdown = OptionEntry(.shutdownDelay, "Délai d’extinction", "hourglass", keywords: "shutdown timeout down arrêt")
    private static let devices = OptionEntry(.bootDevices, "Démarrer depuis", "arrow.up.arrow.down", keywords: "boot order bootdisk ordre disque réseau pxe iso cdrom")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        [start, order, pause, shutdown] + (kind == .virtualMachine ? [devices] : [])
    }

    var body: some View {
        Block(title: "Démarrage") {
            if kind == .virtualMachine {
                Halves {
                    VStack(spacing: 2) { rows }
                    VStack(alignment: .leading, spacing: 2) {
                        // As high as a row, so that both columns stay in step.
                        OptionCaption(Self.devices).frame(height: 44)
                        BootDeviceList(file: file)
                    }
                    .found(as: Self.devices)
                }
            } else {
                OptionGrid { rows }
            }
        }
    }

    @ViewBuilder private var rows: some View {
        SwitchRow(Self.start, isOn: file.binding(.startsAtBoot))
        NumberRow(Self.order, value: file.binding(.startupOrder), prompt: "Indifférent")
            .help("Les plus petits démarrent en premier et s’éteignent en dernier.")
        NumberRow(Self.pause, value: file.binding(.startupDelay), unit: "s", prompt: "Aucune")
        NumberRow(Self.shutdown, value: file.binding(.shutdownDelay), unit: "s", prompt: "Par défaut")
            .help("Ce qu’on lui laisse pour s’éteindre avant de lui couper le courant.")
    }
}

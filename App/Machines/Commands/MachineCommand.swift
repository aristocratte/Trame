import ProxmoxKit
import SwiftUI

/// What can be asked of a machine as a whole.
nonisolated enum MachineCommand: CaseIterable, Hashable, Identifiable {
    case start, resume, reboot, shutdown
    case stop, reset, pause, hibernate
    case takeSnapshot, backUp
    case clone, convertToTemplate, migrate
    case openMonitor
    case delete

    var id: Self { self }

    var title: String { identity.title }
    var symbol: String { identity.symbol }
    /// What Proxmox calls it.
    var name: String { identity.name }
    /// What people call it otherwise.
    var otherNames: [String] { identity.otherNames }

    private var identity: (title: String, symbol: String, name: String, otherNames: [String]) {
        switch self {
        case .start: ("Démarrer", "play.fill", "start", ["allumer", "lancer"])
        case .resume: ("Reprendre", "play.fill", "resume", ["réveiller", "continuer"])
        case .reboot: ("Redémarrer", "arrow.clockwise", "reboot", ["redémarrage", "relancer", "restart"])
        case .shutdown: ("Éteindre", "power", "shutdown", ["arrêt", "arrêter", "stopper", "extinction"])
        case .stop: ("Forcer l’arrêt", "bolt.slash", "stop", ["couper le courant", "tuer", "kill"])
        case .reset: ("Réinitialiser", "arrow.counterclockwise", "reset", ["forcer le redémarrage"])
        case .pause: ("Mettre en pause", "pause", "suspend", ["pause", "figer", "geler"])
        case .hibernate: ("Mettre en veille prolongée", "moon", "hibernate", ["veille", "endormir", "hiberner"])
        case .takeSnapshot: ("Prendre un instantané", "camera", "snapshot", ["instantané", "snapshot", "faire un instantané"])
        case .backUp: ("Sauvegarder", "archivebox", "vzdump", ["faire une sauvegarde", "backup"])
        case .clone: ("Cloner", "plus.square.on.square", "clone", ["clonage", "dupliquer", "copier"])
        case .convertToTemplate: ("Convertir en modèle", "square.stack.3d.up", "template", ["modèle"])
        case .migrate: ("Migrer", "arrow.left.arrow.right", "migrate", ["migration", "déplacer vers un autre serveur"])
        case .openMonitor: ("Moniteur QEMU", "waveform.path.ecg.rectangle", "monitor", ["hmp", "commandes qemu", "déboguer"])
        case .delete: ("Supprimer", "trash", "destroy", ["suppression", "effacer", "détruire"])
        }
    }

    /// Three dots for what still has to be filled in, as in any menu of the Mac.
    var menuTitle: String {
        switch self {
        case .takeSnapshot, .backUp, .clone, .migrate, .openMonitor, .delete: "\(title)…"
        default: title
        }
    }

    /// ⌘R gets a machine going, or going again. ⌘D duplicates, as in the Finder.
    var shortcut: KeyboardShortcut? {
        switch self {
        case .start, .resume, .reboot: KeyboardShortcut("r")
        case .clone: KeyboardShortcut("d")
        default: nil
        }
    }
}

/// How a command goes through.
nonisolated enum Course {
    /// At once, or once the question is answered.
    case launch(MachineJob, Question? = nil)
    /// Asks for the rest first.
    case fill(Form)

    /// One click never stops a machine, and what is lost is said before it is.
    struct Question {
        let text: String
        var consequence: String?
    }

    enum Form: Identifiable {
        case takeSnapshot, backUp
        case clone, migrate, delete
        case openMonitor

        var id: Self { self }
    }
}

nonisolated extension MachineCommand {
    func course(for machine: Machine) -> Course {
        switch self {
        case .start: .launch(.power(.start))
        case .resume: .launch(.power(.resume))
        case .pause: .launch(.power(.pause))
        case .hibernate: .launch(.power(.hibernate))
        case .reboot: .launch(.power(.reboot), .init(text: "Redémarrer \(machine.name)\u{00A0}?"))
        case .shutdown: .launch(.power(.shutdown), .init(text: "Éteindre \(machine.name)\u{00A0}?"))
        case .stop: .launch(.power(.stop), .init(
            text: "Forcer \(machine.name) à s’arrêter\u{00A0}?",
            consequence: "Comme si on coupait le courant\u{00A0}: ce qui n’est pas encore écrit sur ses disques est perdu."
        ))
        case .reset: .launch(.power(.reset), .init(
            text: "Réinitialiser \(machine.name)\u{00A0}?",
            consequence: "Elle repart sans s’être éteinte\u{00A0}: ce qui n’est pas encore écrit sur ses disques est perdu."
        ))
        case .convertToTemplate: .launch(.convertToTemplate, .init(
            text: "Convertir \(machine.name) en modèle\u{00A0}?",
            consequence: "C’est définitif\u{00A0}: un modèle ne démarre plus, il sert à créer des clones."
        ))
        case .takeSnapshot: .fill(.takeSnapshot)
        case .backUp: .fill(.backUp)
        case .clone: .fill(.clone)
        case .migrate: .fill(.migrate)
        case .openMonitor: .fill(.openMonitor)
        case .delete: .fill(.delete)
        }
    }
}

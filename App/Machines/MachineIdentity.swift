import Foundation
import ProxmoxKit
import SwiftUI

nonisolated extension Machine {
    /// `VM 110`, `CT 109`: how Proxmox and its command line call it.
    var reference: String {
        "\(kind == .virtualMachine ? "VM" : "CT") \(id)"
    }

    var symbol: String {
        kind == .virtualMachine ? "display" : "shippingbox"
    }
}

nonisolated extension Machine {
    /// Why Proxmox would not give a new machine the number that has been typed. `nil` when it would.
    static func numberFlaw(in text: String, beside others: [Machine]) -> String? {
        guard let id = Int(text), (100...999_999_999).contains(id) else { return "Un nombre à partir de 100" }
        return others.first { $0.id == id }.map { "Pris par \($0.name)" }
    }
}

nonisolated extension ClusterSnapshot {
    func machine(_ id: Machine.ID) -> Machine? {
        machines.first { $0.id == id }
    }
}

extension ServerSession {
    /// `En marche`, or what is happening to it.
    func status(of machine: Machine) -> (text: String, color: Color) {
        if let job = jobs[machine.id], job.isRunning { return ("\(job.action.title)…", Theme.accent) }
        if let lock = machine.lock { return (Self.meaning(ofLock: lock), Theme.warning) }
        return switch machine.state {
        case .running: ("En marche", Theme.good)
        case .paused: ("En pause", Theme.warning)
        case .stopped: ("Éteinte", Theme.muted)
        case .template: ("Modèle", Theme.muted)
        case .unknown: (snapshot?.isStarting(machine.node) == true ? "En attente" : "État inconnu", Theme.muted)
        }
    }

    /// Proxmox holds a machine while it works on it, and keeps holding it when that failed.
    private static func meaning(ofLock lock: String) -> String {
        switch lock {
        case "backup": "Sauvegarde en cours"
        case "clone": "Clonage en cours"
        case "create": "Création en cours"
        case "destroyed": "Suppression en cours"
        case "disk": "Changement de disque en cours"
        case "migrate": "Migration en cours"
        case "rollback": "Retour à un instantané en cours"
        case "snapshot", "snapshot-delete": "Instantané en cours"
        case "suspended": "En veille prolongée"
        case "suspending": "Mise en veille en cours"
        default: "Verrouillée (\(lock))"
        }
    }

    /// Or held by Proxmox, which then refuses anything else.
    func isWorking(on machine: Machine) -> Bool {
        jobs[machine.id]?.isRunning == true || machine.lock != nil
    }

    /// The colour of its symbol, wherever it shows. `nil` when nothing is going on.
    func tint(of machine: Machine) -> Color? {
        if jobs[machine.id]?.failure != nil { return Theme.danger }
        // Asleep, it is held too, and nothing is being done to it.
        if isWorking(on: machine), machine.lock != "suspended" || jobs[machine.id]?.isRunning == true { return Theme.accent }
        return switch machine.state {
        case .running: Theme.good
        case .paused: Theme.warning
        case .stopped, .template, .unknown: nil
        }
    }
}

extension MachineJob {
    var title: String {
        switch self {
        case .power(let action): action.title
        case .shutDown: PowerAction.shutdown.title
        case .takeSnapshot(let name, _, _): "Instantané \(name)"
        case .restoreSnapshot(let name): "Retour à \(name)"
        case .deleteSnapshot(let name): "Suppression \(name.withDe)"
        case .backUp(let options): "Sauvegarde sur \(options.storage)"
        case .restoreBackup, .restoreChanged: "Restauration d’une sauvegarde"
        case .growDisk(let disk, let size): "Agrandissement \(disk.withDe) à \(Amount.text(size))"
        case .moveDisk(let disk, let storage, _): "Déplacement \(disk.withDe) vers \(storage)"
        case .convertDisk(let disk, let format, let storage, _): "Déplacement \(disk.withDe) vers \(storage) en \(format.rawValue)"
        case .giveDisk(let disk, let machine, _): "Transfert \(disk.withDe) à la machine \(machine)"
        case .clone(let options): "Clonage vers \(options.name)"
        case .convertToTemplate: "Conversion en modèle"
        case .migrate(let node, _, _): "Migration vers \(node)"
        case .delete: "Suppression"
        }
    }
}

extension PowerAction {
    fileprivate var title: String {
        switch self {
        case .start: "Démarrage"
        case .shutdown: "Extinction"
        case .reboot: "Redémarrage"
        case .stop: "Arrêt forcé"
        case .reset: "Réinitialisation"
        case .pause: "Mise en pause"
        case .resume: "Reprise"
        case .hibernate: "Mise en veille prolongée"
        }
    }
}

extension Configuration {
    /// `Debian`, `Linux`, `Windows 11`: what Proxmox was told, in readable form.
    var systemName: String? {
        let system = self[.system]
        return system.isEmpty ? nil : GuestSystem.all.first { $0.value == system }?.title ?? system
    }
}

/// The systems Proxmox knows by name.
nonisolated enum GuestSystem {
    static let virtualMachine = [
        Choice("l26", "Linux"), Choice("win11", "Windows 11"), Choice("win10", "Windows 10"), Choice("win8", "Windows 8"), Choice("win7", "Windows 7"),
        Choice("w2k8", "Windows Server 2008"), Choice("wvista", "Windows Vista"), Choice("w2k3", "Windows Server 2003"), Choice("wxp", "Windows XP"),
        Choice("w2k", "Windows 2000"), Choice("l24", "Linux 2.4"), Choice("solaris", "Solaris"), Choice("other", "Autre"),
    ]
    static let container = [
        Choice("debian", "Debian"), Choice("ubuntu", "Ubuntu"), Choice("alpine", "Alpine"), Choice("archlinux", "Arch Linux"), Choice("fedora", "Fedora"),
        Choice("centos", "CentOS"), Choice("opensuse", "openSUSE"), Choice("nixos", "NixOS"), Choice("gentoo", "Gentoo"), Choice("devuan", "Devuan"),
        Choice("unmanaged", "Autre"),
    ]
    static let all = virtualMachine + container
}

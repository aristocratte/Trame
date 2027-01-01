import ProxmoxKit

/// A machine as its commands see it: what makes sense now, and why the rest does not.
nonisolated struct Situation {
    let machine: Machine
    /// What it was asked from here and has not finished.
    let job: MachineJob?
    let hasOtherNode: Bool

    /// What is asked every day.
    var main: [MachineCommand] {
        machine.state == .template ? [.clone] : [.start, .resume, .reboot, .shutdown].filter { misfit(of: $0) == nil }
    }

    /// Everything else, by family. What makes no sense for this machine is left out.
    var others: [[MachineCommand]] {
        let families: [[MachineCommand]] = [
            [.stop, .reset, .pause, .hibernate], [.takeSnapshot, .backUp], [.clone, .convertToTemplate, .migrate], [.openMonitor], [.delete],
        ]
        return families.map { $0.filter { misfit(of: $0) == nil && !main.contains($0) } }.filter { !$0.isEmpty }
    }

    /// Proxmox lets the power be cut in the middle of a shutdown, not of a reboot: it would wait for its lock, then give up.
    var isShuttingDown: Bool { job?.isShutdown == true }

    func allows(_ command: MachineCommand) -> Bool { refusal(of: command) == nil }

    /// Why a command cannot go through now, in a few words. `nil` when it can.
    func refusal(of command: MachineCommand) -> String? { misfit(of: command) ?? (isFree(for: command) ? nil : "Elle est occupée") }

    /// A machine does one thing at a time. Only cutting the power interrupts it, when it is shutting down.
    private func isFree(for command: MachineCommand) -> Bool {
        switch command {
        case .stop where isShuttingDown: true
        case .resume, .delete: job == nil && (machine.lock == nil || isHibernated)
        default: job == nil && machine.lock == nil
        }
    }

    /// What has nothing to do with the moment: the machine is not of the right kind, or not in the right state.
    private func misfit(of command: MachineCommand) -> String? {
        // Proxmox says nothing either of a machine it is making: that one is held.
        if machine.state == .unknown, machine.lock == nil { return "Pas de nouvelles de son serveur" }
        switch command.course(for: machine) {
        case .launch(.power(let action), _):
            if action.needsVirtualMachine, machine.kind == .container { return "Pour les machines virtuelles" }
            return misfit(of: action)
        case .launch(.convertToTemplate, _): return machine.state == .template ? "C’est déjà un modèle" : nil
        case .fill(.takeSnapshot): return machine.state == .template ? "Un modèle ne change pas" : nil
        case .fill(.migrate): return hasOtherNode ? nil : "Il faut un deuxième serveur"
        case .fill(.openMonitor):
            if machine.kind == .container { return "Pour les machines virtuelles" }
            return machine.load == nil ? "Elle est éteinte" : nil
        case .launch, .fill: return nil
        }
    }

    private func misfit(of action: PowerAction) -> String? {
        switch machine.state {
        case .template: "Un modèle ne démarre pas"
        case .running: action == .start ? "Elle est déjà allumée" : action == .resume ? "Elle n’est pas en pause" : nil
        // Its system cannot hear anything.
        case .paused: action == .resume || action == .stop ? nil : "Elle est en pause"
        case .stopped where isHibernated: action == .resume ? nil : "Elle est en veille"
        case .stopped: action == .start ? nil : "Elle est éteinte"
        case .unknown: nil
        }
    }

    /// Its memory waits on a disk for the next start. Proxmox calls that a lock.
    private var isHibernated: Bool { machine.state == .stopped && machine.lock == "suspended" }
}

nonisolated extension MachineJob {
    /// Whether it asks the system inside to stop, on whatever terms.
    var isShutdown: Bool {
        switch self {
        case .power(.shutdown), .shutDown: true
        default: false
        }
    }
}

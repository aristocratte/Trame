import ProxmoxKit

/// What can be done to a disk besides its options.
nonisolated enum DiskCommand: CaseIterable {
    case grow, move, give, unplug, destroy
}

/// What decides whether a command can be used on a disk now.
nonisolated struct DiskSituation: Hashable {
    let kind: Machine.Kind
    let isOn: Bool
    /// A job is under way.
    let isBusy: Bool
    /// Proxmox refuses to take away its disks.
    let isProtected: Bool
    /// What is about to happen to the disk, that a job would get in the way of.
    let change: Change?
    let hasOtherStorage: Bool
    let hasOtherMachine: Bool

    enum Change: Hashable {
        /// Made here, and still to be applied.
        case unapplied
        case waitingForRestart
    }

    /// Whether a command means anything for such a disk.
    static func isOffered(_ command: DiskCommand, for disk: Disk) -> Bool {
        let isVolume = disk.storage != nil && disk.use != .media
        return switch command {
        case .grow: disk.canGrow
        case .move: isVolume
        case .give: isVolume && disk.id != "rootfs" && disk.use != .firmware && disk.use != .trustedModule
        case .unplug: disk.use != .unused && disk.id != "rootfs"
        case .destroy: disk.use == .unused
        }
    }

    /// Why a command cannot be used now, `nil` when it can.
    func obstacle(to command: DiskCommand, on disk: Disk) -> String? {
        if command == .unplug || command == .destroy { return isProtected ? "La machine est protégée" : nil }
        if command == .move, !hasOtherStorage { return "Aucun autre stockage pour des disques" }
        if command == .give, !hasOtherMachine { return kind == .container ? "Aucun autre conteneur sur ce nœud" : "Aucune autre machine virtuelle sur ce nœud" }
        if isOn, needsPowerOff(command, on: disk) { return "Quand la machine est éteinte" }
        // The job would work on the disk as it is, and the change would then bring back the old one.
        switch change {
        case .unapplied: return "Appliquez d’abord les modifications"
        case .waitingForRestart: return "Redémarrez d’abord la machine"
        case nil: return isBusy ? "Une tâche est en cours" : nil
        }
    }

    private func needsPowerOff(_ command: DiskCommand, on disk: Disk) -> Bool {
        switch command {
        case .move: kind == .container || disk.use == .trustedModule
        // One that is unplugged is not in use.
        case .give: disk.use != .unused
        case .grow, .unplug, .destroy: false
        }
    }
}

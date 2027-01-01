import ProxmoxKit

/// What is plugged into a machine: now, after a restart, and once what is being changed here has been applied.
nonisolated struct Inventory: Hashable {
    let running: Configuration
    let stored: Configuration
    let wanted: Configuration

    /// How a part stands, from the option it is written in.
    enum Presence: Hashable {
        case settled
        /// Added here. Proxmox makes it when the changes are applied.
        case planned
        /// Taken away here.
        case leaving
        /// Taken away already, but a running machine only lets go of it at its next start.
        case leavingAtRestart
    }

    func presence(of option: String) -> Presence {
        if wanted[option] != nil { return stored[option] == nil && running[option] == nil ? .planned : .settled }
        return stored[option] == nil ? .leavingAtRestart : .leaving
    }

    /// With what is on its way out: that stays on show until it has gone, and its slot is not free before.
    var everything: Configuration {
        [stored, running].reduce(into: wanted) { all, before in
            for (option, text) in before.options where all[option] == nil { all[option] = text }
        }
    }

    /// The one the machine starts from leads, whatever its bus.
    var disks: [Disk] {
        let start = everything.startDisk
        return everything.disks.sorted { $0.id == start && $1.id != start }
    }
}

extension MachineFile {
    var inventory: Inventory {
        Inventory(running: setup.value?.current ?? Configuration(), stored: setup.value?.next ?? Configuration(), wanted: configuration)
    }

    /// Takes over what a sheet has set up.
    func plug(_ part: PartDraft, inPlaceOf old: String? = nil) {
        var wanted = configuration
        wanted.plug(part, inPlaceOf: old)
        for option in Set([part.slot, old].compactMap(\.self)) { self[option] = wanted[option] }
    }

    /// Leaves a drive with nothing in it.
    func eject(_ drive: Disk.ID) {
        plug(PartDraft(slot: drive, in: configuration).holding("none"))
    }

    /// Brings back something on its way out, as it was.
    func keep(_ option: String) {
        self[option] = inventory.everything[option]
    }
}

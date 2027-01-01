import ProxmoxKit

/// What a running machine takes without a restart.
nonisolated enum Hotplug {
    static func takes(_ option: String, from old: Configuration, to new: Configuration, _ kind: Machine.Kind) -> Bool {
        let family = option.prefix { !$0.isNumber }
        if always.contains(option) || family == "unused" { return true }
        return switch kind {
        case .container: container.contains(option) || family == "net"
        case .virtualMachine: virtualMachine.contains(option) || family == "ipconfig" || canPlug(option, String(family), from: old, to: new)
        }
    }

    private static let always: Set = ["cpulimit", "cpuunits", "description", "hookscript", "onboot", "protection", "startup", "tags"]
    private static let container: Set = ["cores", "memory", "swap"]
    /// The settings of cloud-init are only read at the next start, and written at once.
    private static let virtualMachine: Set = [
        "cicustom", "cipassword", "citype", "ciupgrade", "ciuser", "migrate_downtime", "migrate_speed", "name", "nameserver", "searchdomain", "shares",
        "sshkeys", "vmstatestorage",
    ]

    /// Depends on what may be plugged into this virtual machine, and on what changes.
    private static func canPlug(_ option: String, _ family: String, from old: Configuration, to new: Configuration) -> Bool {
        let allowed = old[.hotplug]
        let (before, after) = (Fields(old[option] ?? ""), Fields(new[option] ?? ""))
        func changes(_ names: String...) -> Bool { names.contains { before[$0] != after[$0] } }

        switch family {
        case "net": return allowed.contains("network")
        case "usb", "tablet": return allowed.contains("usb")
        case "vcpus": return allowed.contains("cpu")
        case "memory": return allowed.contains("memory")
        case "hotplug": return Set(allowed).intersection(["cpu", "memory"]) == Set(new[.hotplug]).intersection(["cpu", "memory"])
        // Its size changes at will, but the device itself comes and goes with the machine.
        case "balloon": return (old["balloon"] == "0") == (new["balloon"] == "0")
        case "agent": return old[.usesGuestAgent] && new[.usesGuestAgent] && !changes("type", "freeze-fs-on-backup")
        case "scsi", "virtio", "ide", "sata":
            let comesAndGoes = ["scsi", "virtio"].contains(family) && allowed.contains("disk")
            guard let disk = old.disk(option), let replacement = new.disk(option) else { return comesAndGoes }
            if disk.use == .media, replacement.use == .media { return true }
            if disk.volume != replacement.volume { return comesAndGoes }
            return !changes("aio", "cache", "discard", "iothread", "product", "queues", "ro", "ssd", "vendor")
        default: return false
        }
    }
}

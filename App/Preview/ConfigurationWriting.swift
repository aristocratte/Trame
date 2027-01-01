import Foundation
import ProxmoxKit

nonisolated extension MachineCopy {
    /// Writes a change as Proxmox would: it makes the disks asked for, names the cards, and keeps what is unplugged.
    /// What a running machine cannot take waits for its next start.
    mutating func write(_ change: ConfigurationChange, on storages: inout StorageCopies) throws(ProxmoxError) {
        try ProxmoxCatalog.check(change, for: kind)
        let before = (written: configuration, running: current)
        for option in change.removals.sorted() { try remove(option, from: &storages) }
        // The root of a container is made before its other volumes.
        for (option, value) in change.values.sorted(by: { ($0.key == "rootfs" ? 0 : 1, $0.key) < ($1.key == "rootfs" ? 0 : 1, $1.key) }) {
            configuration[option] = try written(value, as: option, on: &storages)
        }

        if isOn {
            let setup = (old: before.running, new: configuration)
            for option in change.options where Hotplug.takes(option, from: setup.old, to: setup.new, kind) { run?.configuration[option] = configuration[option] }
        }
        keepUnplugged((before.written.disks + before.running.disks).map(\.volume), on: &storages)
    }

    private mutating func remove(_ option: String, from storages: inout StorageCopies) throws(ProxmoxError) {
        if kind == .container {
            if ["memory", "ostype", "rootfs"].contains(option) { throw .rejected("unable to delete required option '\(option)'") }
            if option == "unprivileged" { throw .rejected("unable to delete read-only option: 'unprivileged'") }
        }
        if let disk = configuration.disk(option) {
            if configuration[.isProtected] {
                throw .rejected("can't remove \(kind == .container ? "CT \(id) " : "")drive '\(option)' - protection mode enabled")
            }
            if disk.use == .unused { try discard(disk, from: &storages) }
        }
        configuration[option] = nil
        forgetInBootOrder(option)
    }

    /// A disk that was already unplugged goes for good.
    private mutating func discard(_ disk: Disk, from storages: inout StorageCopies) throws(ProxmoxError) {
        if !isKept(disk.volume) {
            storages[disk.volume] = nil
        } else if kind == .virtualMachine {
            throw .rejected("unable to delete '\(disk.volume)' - volume is still in use (snapshot?)")
        }
        run?.configuration[disk.id] = nil
    }

    /// What Proxmox really writes when it is given a value.
    private func written(_ value: String, as option: String, on storages: inout StorageCopies) throws(ProxmoxError) -> String {
        if option.hasPrefix("net") { return try card(value, in: option) }
        if Configuration([option: "none"]).disk(option) != nil { return try disk(value, in: option, on: &storages) }
        switch option {
        // The notes of a container come back with the end of their last line, those of a virtual machine without.
        case "description": return value.trimmingCharacters(in: .newlines) + (kind == .container ? "\n" : "")
        case "tags": return Set(value.lowercased().split(separator: ";")).sorted().joined(separator: ";")
        // Never shown again.
        case "cipassword": return "**********"
        case "unprivileged": throw .rejected("unable to modify read-only option: 'unprivileged'")
        case "hookscript" where storages[value]?.kind != .snippet: throw .rejected("script '\(value)' does not exists")
        default: return value
        }
    }

    private func card(_ value: String, in slot: String) throws(ProxmoxError) -> String {
        var card = Configuration([slot: value])
        let bridge = card[.bridge(of: slot)]
        if !bridge.isEmpty, !RecordedServer.bridges.contains(where: { $0.name == bridge }) { throw .invalid(slot, "bridge '\(bridge)' does not exist") }
        if card[.hardwareAddress(of: slot, in: kind)].isEmpty { card[.hardwareAddress(of: slot, in: kind)] = Self.newHardwareAddress() }
        guard kind == .container else { return card[slot] ?? value }
        if card[.cardName(of: slot)].isEmpty { throw .invalid(slot, "invalid format - format error\n\(slot).name: property is missing and it is not optional") }
        var fields = Fields(card[slot] ?? value)
        fields["type"] = "veth"
        return fields.sorted(startingWith: "name").text
    }

    private func disk(_ value: String, in slot: String, on storages: inout StorageCopies) throws(ProxmoxError) -> String {
        var asked = Configuration([slot: value])
        guard let disk = asked.disk(slot) else {
            throw .invalid(slot, "invalid format - format error\n\(slot).\(kind == .container ? "volume" : "file"): property is missing and it is not optional")
        }
        if disk.use == .folder("") { throw .invalid(slot, "invalid format - format error\n\(slot).mp: property is missing and it is not optional") }
        if kind == .container, configuration[.isProtected] { throw .rejected("can't update CT \(id) drive '\(slot)' - protection mode enabled") }
        // An empty drive, or something of the host itself.
        guard let storage = disk.storage else { return value }

        if disk.volume == "\(storage):cloudinit" {
            if let other = (current.disks + configuration.disks).first(where: { $0.isCloudInit && $0.id != slot }) {
                throw .rejected("\(slot) - cloud-init drive is already attached at '\(other.id)'")
            }
            asked[.volume(of: slot)] = try storages.allocate(diskKind, of: 4 << 20, for: id, on: storage, named: "vm-\(id)-cloudinit").id
            asked[.media(of: slot)] = "cdrom"
            return asked[slot] ?? value
        }
        if disk.isPlanned {
            let source = try importedVolume(asked[.importedImage(of: slot)], in: slot, on: storages)
            // Proxmox knows how large the first two are, whatever it is asked for.
            let size = [.firmware, .trustedModule].contains(disk.use) ? 4 << 20 : source?.size ?? disk.size ?? 0
            asked[.volume(of: slot)] = try storages.allocate(diskKind, of: size, holding: source?.content ?? 0, for: id, on: storage).id
        }
        guard let volume = storages[asked[.volume(of: slot)]] else { throw .rejected("volume \(disk.volume) does not exist") }
        guard volume.kind == diskKind || volume.kind == .installer && kind == .virtualMachine else {
            throw .invalid(slot, "content type needs to be 'images' or 'iso'")
        }
        guard !disk.isCloudInit, disk.use != .unused else { return value }
        var fields = Fields(asked[slot] ?? value)
        fields["size"] = volume.size.proxmoxSize
        // The keys Proxmox puts in a new firmware are those of 2023.
        if disk.isPlanned, disk.use == .firmware, fields["pre-enrolled-keys"] == "1" { fields["ms-cert"] = "2023k" }
        // These were about making it.
        (fields["import-from"], fields["format"]) = (nil, nil)
        return fields.sorted(startingWith: "mp").text
    }

    /// The disk a new one starts as a copy of.
    private func importedVolume(_ id: Volume.ID, in slot: String, on storages: StorageCopies) throws(ProxmoxError) -> VolumeCopy? {
        if id.isEmpty { return nil }
        guard let volume = storages[id] else { throw .rejected("volume \(id) does not exist") }
        guard [.virtualMachineDisk, .containerDisk].contains(volume.kind) else {
            throw .invalid(slot, "\(id) has wrong type '\(volume.name.prefix { $0 != "/" })' - needs to be 'images' or 'import'")
        }
        return volume
    }

    /// A disk taken out of a machine is not deleted: it goes to the list of those it does not use. One that is plugged in again leaves that list.
    mutating func keepUnplugged(_ volumes: [Volume.ID], on storages: inout StorageCopies) {
        let plugged = Set((current.disks + configuration.disks).filter { $0.use != .unused }.map(\.volume))
        let unused = configuration.slots(of: "unused").compactMap(configuration.disk)
        for disk in unused where plugged.contains(disk.volume) { set(disk.id, to: nil) }

        for volume in Set(volumes).subtracting(plugged).subtracting(unused.map(\.volume)).sorted() {
            // Something of the host, an installer, or the disk of another machine.
            guard let disk = storages[volume], disk.machine == id else { continue }
            if disk.isCloudInit {
                storages[volume] = nil
            } else if kind == .virtualMachine || !isKept(volume), let slot = configuration.freeSlot(of: "unused", below: 256) {
                set(slot, to: volume)
            }
        }
    }

    var diskKind: Volume.Kind { kind == .container ? .containerDisk : .virtualMachineDisk }

    /// Those Proxmox makes up all start alike.
    static func newHardwareAddress() -> String {
        "BC:24:11" + (0..<3).map { _ in String(format: ":%02X", UInt8.random(in: 0...255)) }.joined()
    }
}

nonisolated extension Disk {
    /// `vm-110-disk-1`
    var volumeName: String { VolumeCopy.name(in: volume) }
}

nonisolated extension Fields {
    /// In the order Proxmox writes them: what the thing is, then the rest by name.
    fileprivate func sorted(startingWith first: String) -> Fields {
        var sorted = Fields("")
        sorted.main = main
        for name in names.sorted(by: { ($0 == first ? 0 : 1, $0) < ($1 == first ? 0 : 1, $1) }) { sorted[name] = self[name] }
        return sorted
    }
}

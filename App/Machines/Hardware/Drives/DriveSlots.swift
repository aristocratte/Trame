import Foundation
import ProxmoxKit

/// What the disks of a virtual machine are plugged into.
nonisolated enum DiskBus: String, CaseIterable, Sendable {
    case scsi, virtio, sata, ide

    init?(slot: String) {
        self.init(rawValue: slot.trimmingCharacters(in: .decimalDigits))
    }

    var title: String {
        switch self {
        case .scsi: "SCSI"
        case .virtio: "VirtIO"
        case .sata: "SATA"
        case .ide: "IDE"
        }
    }

    var slots: [String] {
        let count = Configuration.buses.first { $0.name == rawValue }?.count ?? 0
        return (0..<count).map { "\(rawValue)\($0)" }
    }

    /// `virtio` disks have no such notion, and no world wide name either.
    var canLookLikeSSD: Bool { self != .virtio }
    var canBeReadOnly: Bool { self == .scsi || self == .virtio }
    /// By its maker and its model.
    var canBeNamed: Bool { self == .scsi }

    /// SCSI disks share the thread of their controller, unless each has its own controller.
    func canHaveOwnThread(with controller: String) -> Bool {
        self == .virtio || self == .scsi && controller == "virtio-scsi-single"
    }

}

extension PartDraft {
    /// Takes the disk to another slot, without what the new bus cannot do: Proxmox would refuse it all.
    nonisolated mutating func plug(into slot: String) {
        move(to: slot)
        guard let bus = DiskBus(slot: slot) else { return }
        if !bus.canLookLikeSSD { (self[.looksLikeSSD(slot)], self[.worldWideName(of: slot)]) = (false, "") }
        if !bus.canBeReadOnly { (self[.isReadOnly(slot)], self[.hasOwnThread(slot)]) = (false, false) }
        if !bus.canBeNamed { (self[.vendorName(of: slot)], self[.productName(of: slot)]) = ("", "") }
    }
}

/// Where a new disk or drive can go in a machine.
nonisolated struct DriveSlots: Hashable {
    /// With what is on its way out, whose slot is not free yet.
    let taken: Configuration

    func free(on bus: DiskBus) -> [String] {
        bus.slots.filter { taken[$0] == nil }
    }

    /// Next to the disks already there. Without any, where the system inside needs no driver.
    var forDisk: String? {
        let used = Dictionary(grouping: taken.disks.filter { $0.use == .data }.compactMap { DiskBus(slot: $0.id) }, by: \.self)
        let usual: [DiskBus] = taken[.system].hasPrefix("l2") ? [.scsi, .virtio, .sata, .ide] : [.sata, .ide, .scsi, .virtio]
        return usual.sorted { used[$0, default: []].count > used[$1, default: []].count }.lazy.compactMap { free(on: $0).first }.first
    }

    /// `ide2` first, as Proxmox does. There is no drive for discs on VirtIO.
    var forDisc: String? {
        ["ide2"].first { taken[$0] == nil } ?? Self.busesForDiscs.lazy.compactMap { free(on: $0).first }.first
    }

    static let busesForDiscs: [DiskBus] = [.ide, .sata, .scsi]

    /// For a container.
    var forVolume: String? { taken.freeSlot(of: "mp", below: 256) }

    /// For a disk that comes from another machine. An unplugged volume says nothing of the folder it would show up as, so it stays unplugged in a container.
    func slot(for disk: Disk, in kind: Machine.Kind) -> String? {
        switch kind {
        case .virtualMachine: forDisk
        case .container: disk.use == .unused ? taken.freeSlot(of: "unused", below: 256) : forVolume
        }
    }
}

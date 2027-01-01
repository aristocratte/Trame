import Foundation
import ProxmoxKit
import SwiftUI

nonisolated extension HostDisk {
    /// `256 Go NVMe`
    var nature: String {
        let kind = switch kind {
        case .nvme: "NVMe"
        case .ssd: "SSD"
        case .hdd: "disque dur"
        case .usb: "USB"
        case .unknown: ""
        }
        return "\(Amount.text(size)) \(kind)".trimmingCharacters(in: .whitespaces)
    }

    var name: String { model.isEmpty ? path : model }

    /// `nvme0n1`
    static func shortPath(_ path: String) -> String { path.hasPrefix("/dev/") ? String(path.dropFirst(5)) : path }

    /// Everything that is on it, in a few words: said before it is lost.
    var contents: String {
        let uses = ([use] + partitions.map(\.use)).compactMap(\.self)
        return uses.isEmpty ? (partitions.isEmpty ? "Vide" : "\(partitions.count) partitions") : uses.joined(separator: ", ")
    }

    /// Whether the host lives on it, or something is mounted from it: it is not to be touched.
    var isInUse: Bool { isMounted || partitions.contains(where: \.isMounted) || ([use] + partitions.map(\.use)).contains { ["LVM", "ZFS", "BIOS boot", "EFI", "Ceph OSD", "Device Mapper"].contains($0) } }
}

extension HostDisk.Health {
    var words: (text: String, color: Color) {
        switch self {
        case .good: ("Sain", Theme.good)
        case .failing: ("Sur le point de lâcher", Theme.danger)
        case .unknown: ("Santé inconnue", Theme.muted)
        }
    }
}

nonisolated extension DiskPool {
    var nature: String {
        switch kind {
        case .lvm: "Groupe LVM"
        case .thin(let group): "LVM-thin dans \(group)"
        case .zfs: "ZFS"
        case .folder: "Dossier"
        }
    }

    var symbol: String { kind == .folder ? "folder" : "square.stack.3d.up" }

    /// A mirror that has lost a disk still works, and is about to lose everything.
    var isDegraded: Bool { state.map { $0 != "ONLINE" } ?? false }
}

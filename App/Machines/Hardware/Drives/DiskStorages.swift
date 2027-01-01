import ProxmoxKit
import SwiftUI

extension ClusterSnapshot {
    /// Where a disk can be moved: to another storage, or to its own when it is a file that can be written there in another format.
    func destinations(of disk: Disk, in machine: Machine) -> [Storage] {
        diskStorages(for: machine).filter { $0.name != disk.storage || disk.format != nil && disk.takesFormats(in: machine.kind) }
    }

    /// Those a machine can hand a disk over to: of the same kind, on the same node.
    func peers(of machine: Machine) -> [Machine] {
        machines.filter { $0.kind == machine.kind && $0.node == machine.node && $0.id != machine.id && $0.state != .template }
    }
}

nonisolated extension Configuration {
    /// The volumes that go wherever the machine goes: all but the discs in its drives.
    var carriedVolumes: [Disk] { disks.filter { $0.storage != nil && ($0.use != .media || $0.isCloudInit) } }
}

nonisolated extension Disk {
    /// The volumes of a container are not files, and Proxmox writes what a TPM remembers in its own way.
    func takesFormats(in kind: Machine.Kind) -> Bool { kind == .virtualMachine && use != .trustedModule }
}

extension Storage {
    /// What it has left, in GiB.
    var freeSpace: Double { Double(usage?.free ?? 0) / 1_073_741_824 }
}

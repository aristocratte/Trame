import ProxmoxKit

/// The disk a machine starts from, while it is still to be made.
nonisolated struct MainDisk: Equatable, Sendable {
    let slot: Disk.ID
    let request: DiskRequest
    /// It takes the size of the image it is a copy of.
    let isCopy: Bool
}

nonisolated extension Configuration {
    /// `nil` when there is none.
    func mainDisk(in kind: Machine.Kind) -> MainDisk? {
        guard let slot = kind == .container ? "rootfs" : startDisk, let request = DiskRequest(volume: self[.volume(of: slot)]) else { return nil }
        return MainDisk(slot: slot, request: request, isCopy: !self[.importedImage(of: slot)].isEmpty)
    }

    /// What is still to be made on a storage besides one disk, in bytes.
    func promised(on storage: String, besides slot: Disk.ID) -> Int64 {
        planned(on: storage).filter { $0.id != slot }.compactMap(\.size).reduce(0, +)
    }

    /// Asks for a disk where there is none: one like those Proxmox suggests.
    mutating func addMainDisk(on storage: String, in kind: Machine.Kind) {
        guard let slot = kind == .container ? "rootfs" : DriveSlots(taken: self).forDisk else { return }
        self[slot] = DiskRequest(storage: storage, size: kind == .container ? 8 : 32).volume
        if DiskBus(slot: slot)?.canHaveOwnThread(with: self[.diskController]) == true { self[.hasOwnThread(slot)] = true }
    }

    /// Takes the main disk to another storage, with the small ones that were to be made next to it: the settings of UEFI, a TPM, cloud-init.
    mutating func moveMainDisk(to storage: String, in kind: Machine.Kind) {
        guard let disk = mainDisk(in: kind) else { return }
        for other in planned(on: disk.request.storage) where other.id == disk.slot || [.firmware, .trustedModule, .media].contains(other.use) {
            self[.volume(of: other.id)] = storage + other.volume.dropFirst(disk.request.storage.count)
        }
    }

    private func planned(on storage: String) -> [Disk] { disks.filter { $0.isPlanned && $0.storage == storage } }
}

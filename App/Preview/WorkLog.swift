import Foundation
import ProxmoxKit

/// Lines as Proxmox and the tools it runs write them. The interface reads how far a job is in some of them.
nonisolated enum WorkLog {
    static func created(_ volume: String) -> String { "  Logical volume \"\(volume)\" created." }
    static func removed(_ volume: String) -> String { "  Logical volume \"\(volume)\" successfully removed." }
    static func renamed(_ volume: String, to name: String) -> String { "  Renamed \"\(volume)\" to \"\(name)\" in volume group \"pve\"" }
    static func formatted(_ size: Int64) -> [String] {
        // One group of blocks in so many, by powers of 3, 5 and 7, starts with a copy of the first block of all.
        let copies = [1, 3, 5, 7, 9, 25, 27, 49, 81, 125, 243, 343, 625, 729, 2187, 2401, 3125, 6561].map { Int64($0) << 15 }.filter { $0 < size >> 12 }.map(String.init)
        let rows = stride(from: 0, to: copies.count, by: 9).map { copies[$0..<min($0 + 9, copies.count)].joined(separator: ", ") }
        return [
            "Creating filesystem with \(size >> 12) 4k blocks and \(size >> 14) inodes", "Filesystem UUID: \(UUID().uuidString.lowercased())",
            "Superblock backups stored on blocks: ",
        ] + rows.map { "\t\($0)" }
    }
    /// Said at each start of a virtual machine whose firmware was set up before 2026.
    static func oldCertificates(in machine: Machine.ID) -> [String] {
        [
            "EFI disk without 'ms-cert=2023k' option, suggesting that not all UEFI 2023",
            "certificates from Microsoft are enrolled yet. The UEFI 2011 certificates expire",
            "in June 2026! The new certificates are required for secure boot update for Windows",
            "and common Linux distributions. Use 'Disk Action > Enroll Updated Certificates'",
            "in the UI or, while the VM is shut down, run 'qm enroll-efi-keys \(machine)' to enroll",
            "the new certificates.",
            "",
            "For Windows with BitLocker, run the following command inside Powershell:",
            "  manage-bde -protectors -disable <drive>",
            "for each drive with BitLocker (for example, <drive> could be 'C:').",
            "This is required for each drive with BitLocker before proceeding with enrollment.",
            "Otherwise, you will be prompted for the BitLocker recovery key on the next boot.",
        ]
    }

    /// Every tenth of the way through a disk. A small one is over before there is anything to say.
    static func progress(through size: Int64, _ line: (_ percent: Int, _ done: Int64) -> String) -> [String] {
        size < 1 << 30 ? [] : stride(from: 10, through: 100, by: 10).map { line($0, size / 100 * Int64($0)) }
    }

    /// `transferred 8.0 GiB of 80.0 GiB (10.00%)`
    static func transfer(of size: Int64) -> [String] {
        progress(through: size) { "transferred \($1.binaryText) of \(size.binaryText) (\($0).00%)" }
    }
}

nonisolated extension Int64 {
    /// `80.0 GiB`
    var binaryText: String {
        var (amount, units) = (Double(self), ["B", "KiB", "MiB", "GiB", "TiB"][...])
        while amount >= 1024, units.count > 1 { (amount, units) = (amount / 1024, units.dropFirst()) }
        return String(format: "%.1f ", amount) + (units.first ?? "")
    }

    /// In the largest unit that keeps it whole, as in a configuration: `32G`, `646144K`.
    var proxmoxSize: String {
        var (amount, units) = (self, ["", "K", "M", "G", "T"][...])
        while amount > 0, amount % 1024 == 0, units.count > 1 { (amount, units) = (amount / 1024, units.dropFirst()) }
        return "\(amount)\(units.first ?? "")"
    }
}

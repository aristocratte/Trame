import Foundation
import ProxmoxKit

/// The installers the copy finds on the web. It never goes there: it knows a few sites, and what they have.
nonisolated enum InstallerShelf {
    enum Answer {
        /// With its size.
        case file(Int64)
        case notFound
        case unknownHost
    }

    static func answer(at address: URL) -> Answer {
        let host = address.host()?.lowercased() ?? ""
        let known = files.filter { host == $0.host || host.hasSuffix(".\($0.host)") }
        if known.isEmpty { return .unknownHost }
        let name = address.lastPathComponent.lowercased()
        guard let match = known.first(where: { $0.words.split(separator: " ").allSatisfy(name.contains) }) else { return .notFound }
        return .file(match.megabytes * 1_000_000)
    }

    /// What the server is told of an address, or how it fails.
    static func file(at address: URL) throws(ProxmoxError) -> RemoteFile {
        guard let port = ["http": 80, "https": 443][address.scheme ?? ""] else { throw .invalid("url", "value does not match the regex pattern") }
        switch answer(at: address) {
        case .file(let size):
            return RemoteFile(address: address, name: String(address.path(percentEncoded: true).split(separator: "/").last ?? ""), size: size)
        case .notFound: throw .rejected("invalid server response: '404 Not Found'")
        case .unknownHost:
            throw .rejected("invalid server response: '500 Can't connect to \(address.host() ?? ""):\(address.port ?? port) (Name or service not known)'")
        }
    }

    /// Of one site, the first whose words are all in the name of the file.
    private static let files: [(host: String, words: String, megabytes: Int64)] = [
        ("debian.org", "debian live .iso", 3400), ("debian.org", "debian dvd .iso", 3900), ("debian.org", "debian .iso", 790),
        ("ubuntu.com", "ubuntu desktop .iso", 6100), ("ubuntu.com", "ubuntu .iso", 3200),
        ("alpinelinux.org", "alpine virt .iso", 68), ("alpinelinux.org", "alpine .iso", 360),
        ("pkgbuild.com", "archlinux .iso", 1450), ("archlinux.org", "archlinux .iso", 1450),
        ("fedoraproject.org", "fedora netinst .iso", 1150), ("fedoraproject.org", "fedora .iso", 2900), ("fedorapeople.org", "virtio-win .iso", 790),
        ("rockylinux.org", "rocky dvd .iso", 8900), ("rockylinux.org", "rocky .iso", 1600), ("almalinux.org", "almalinux dvd .iso", 8800), ("almalinux.org", "almalinux .iso", 1500),
        ("centos.org", "centos .iso", 1100), ("opensuse.org", "net .iso", 350), ("opensuse.org", "suse .iso", 4400), ("nixos.org", "nixos .iso", 1500),
        ("freebsd.org", "freebsd bootonly .iso", 480), ("freebsd.org", "freebsd .iso", 1250), ("opnsense.org", "opnsense .iso", 520),
        ("kali.org", "kali .iso", 4600), ("truenas.com", "truenas .iso", 1950), ("proxmox.com", "proxmox .iso", 1650), ("system-rescue.org", "systemrescue .iso", 1200),
        ("microsoft.com", "win10 .iso", 6100), ("microsoft.com", "win .iso", 7900), ("microsoft.com", "server .iso", 5900),
    ]
}

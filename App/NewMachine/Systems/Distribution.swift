import Foundation

/// A system, and the words of a file's name that give it away.
nonisolated struct Distribution: Sendable {
    let name: String
    /// All of them are there. Its version comes after the first.
    let words: [String]
    var guest = "l26"
    /// The first version that is Linux, for one that was something else before.
    var linuxSince: Int?
    var hardware = KnownSystem.Hardware.virtIO
    /// In MiB, when it takes more than usual.
    var memory: Int?
    var application: Application?

    private init(_ name: String, _ words: String..., guest: String = "l26", linuxSince: Int? = nil, hardware: KnownSystem.Hardware = .virtIO, memory: Int? = nil, application: Application? = nil) {
        (self.name, self.words, self.guest, self.linuxSince) = (name, words, guest, linuxSince)
        (self.hardware, self.memory, self.application) = (hardware, memory, application)
    }

    /// Those people start from most, first. Proxmox always has them in its catalogue.
    static let usual = ["Debian", "Ubuntu", "Alpine", "Fedora", "Arch Linux"]

    /// Where a system goes among others: the best known first.
    static func rank(of name: String) -> Int { usual.firstIndex(of: name) ?? usual.count + (known.firstIndex { $0.name == name } ?? known.count) }

    func guest(of release: String?) -> String {
        guard let linuxSince, let first = release.flatMap({ Int($0.prefix { $0 != "." }) }) else { return guest }
        return first < linuxSince ? "other" : guest
    }

    /// `nil` for one nobody here knows.
    static func found(in file: FileWords) -> (Distribution, release: String?)? {
        for distribution in known {
            guard let start = distribution.start(in: file.inOrder) else { continue }
            // `debian12.iso` is Debian 12 too.
            let glued = file.inOrder[start].dropFirst(distribution.words[0].count)
            return (distribution, ([String(glued)] + file.inOrder[(start + 1)...]).lazy.compactMap { FileWords.release($0) }.first)
        }
        return nil
    }

    private func start(in file: [String]) -> Int? {
        guard words.dropFirst().allSatisfy(file.contains) else { return nil }
        return file.firstIndex { $0 == words[0] || $0.hasPrefix(words[0]) && FileWords.release($0.dropFirst(words[0].count)) != nil }
    }

    /// The most precise first: CentOS Stream is not CentOS.
    private static let known = [
        Distribution("Debian", "debian"),
        Distribution("Ubuntu", "ubuntu"), Distribution("Kubuntu", "kubuntu", memory: 4096), Distribution("Xubuntu", "xubuntu", memory: 4096), Distribution("Lubuntu", "lubuntu"),
        Distribution("Alpine", "alpine"),
        Distribution("Fedora CoreOS", "fedora", "coreos"), Distribution("Fedora", "fedora"),
        Distribution("Arch Linux", "archlinux"), Distribution("Arch Linux", "arch"),
        Distribution("Rocky Linux", "rockylinux"), Distribution("Rocky Linux", "rocky"),
        Distribution("AlmaLinux", "almalinux"),
        Distribution("CentOS Stream", "centos", "stream"), Distribution("CentOS", "centos"),
        Distribution("openSUSE Tumbleweed", "opensuse", "tumbleweed"), Distribution("openSUSE", "opensuse"), Distribution("openSUSE", "leap"),
        Distribution("NixOS", "nixos"), Distribution("Devuan", "devuan"), Distribution("Gentoo", "gentoo"), Distribution("openEuler", "openeuler"),
        Distribution("Kali Linux", "kali"),
        Distribution("Linux Mint", "linuxmint", memory: 4096), Distribution("LMDE", "lmde", memory: 4096),
        Distribution("Pop!_OS", "pop", "os", memory: 4096), Distribution("Zorin OS", "zorin", memory: 4096), Distribution("elementary OS", "elementaryos", memory: 4096),
        Distribution("Manjaro", "manjaro", memory: 4096), Distribution("EndeavourOS", "endeavouros", memory: 4096), Distribution("CachyOS", "cachyos", memory: 4096),
        Distribution("Bazzite", "bazzite", memory: 4096), Distribution("Nobara", "nobara", memory: 4096), Distribution("MX Linux", "mx", memory: 4096),
        Distribution("Parrot", "parrot", memory: 4096), Distribution("Tails", "tails"), Distribution("Void Linux", "void"), Distribution("Slackware", "slackware64"),
        Distribution("Oracle Linux", "oraclelinux"), Distribution("RHEL", "rhel"),

        Distribution("Proxmox VE", "proxmox", "ve", memory: 4096),
        Distribution("Proxmox Backup Server", "proxmox", "backup", "server"),
        Distribution("Proxmox Datacenter Manager", "proxmox", "datacenter", "manager"),
        Distribution("Proxmox Mail Gateway", "proxmox", "mail", "gateway", memory: 4096, application: .mailGateway),
        Distribution("Proxmox Mail Gateway", "proxmox", "mailgateway", memory: 4096, application: .mailGateway),
        // Up to 13, it was made of FreeBSD.
        Distribution("TrueNAS", "truenas", linuxSince: 20, memory: 8192),
        Distribution("openmediavault", "openmediavault"), Distribution("YunoHost", "yunohost"), Distribution("Home Assistant", "haos"),
        Distribution("XCP-ng", "xcp", "ng", memory: 4096), Distribution("Talos", "talos"), Distribution("Flatcar", "flatcar"),
        Distribution("VyOS", "vyos"), Distribution("IPFire", "ipfire"), Distribution("OpenWrt", "openwrt"),
        Distribution("Clonezilla", "clonezilla"), Distribution("GParted", "gparted"), Distribution("SystemRescue", "systemrescue"),

        Distribution("OPNsense", "opnsense", guest: "other"),
        Distribution("pfSense", "pfsense", guest: "other"), Distribution("Netgate Installer", "netgate", guest: "other"),
        Distribution("FreeBSD", "freebsd", guest: "other"), Distribution("OpenBSD", "openbsd", guest: "other"), Distribution("NetBSD", "netbsd", guest: "other"),
        Distribution("VMware ESXi", "vmware", "vmvisor", guest: "other", hardware: .ordinary, memory: 8192),
        Distribution("Haiku", "haiku", guest: "other"), Distribution("ReactOS", "reactos", guest: "other", hardware: .ordinary),
        Distribution("Solaris", "solaris", guest: "solaris", hardware: .ordinary), Distribution("OmniOS", "omnios", guest: "solaris", hardware: .ordinary),
    ]
}

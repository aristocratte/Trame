import ProxmoxKit

/// What a package is called by people, and how soon it deserves a look.
nonisolated struct PackageWords {
    let title: String
    let symbol: String
    /// The lower, the sooner. What nobody has heard of comes last.
    let rank: Int

    /// What is reached from outside or keeps secrets comes first, then what the server is made of.
    private static let known: [(package: String, title: String, symbol: String)] = [
        ("proxmox-kernel-", "Noyau Linux", "cpu"), ("pve-kernel-", "Noyau Linux", "cpu"), ("openssh-server", "SSH", "terminal"), ("libssl3", "OpenSSL", "lock"), ("libssl3t64", "OpenSSL", "lock"),
        ("pve-manager", "Proxmox VE", "server.rack"), ("pve-qemu-kvm", "QEMU, pour les VM", "desktopcomputer"), ("lxc-pve", "LXC, pour les conteneurs", "shippingbox"),
        ("libpve-access-control", "Comptes de Proxmox", "person.2"), ("tailscale", "Tailscale", "network"), ("cloudflared", "Tunnel Cloudflare", "network"),
        ("libc6", "Bibliothèque C", "books.vertical"), ("libgnutls30", "GnuTLS", "lock"), ("libgnutls30t64", "GnuTLS", "lock"), ("systemd", "systemd", "gearshape.2"), ("sudo", "sudo", "person.badge.key"),
        ("libpam-modules", "Ouverture de session", "person.badge.key"), ("login", "Comptes Linux", "person.badge.key"), ("bind9-host", "Outils DNS", "network"), ("libkrb5-3", "Kerberos", "lock"),
        ("smbclient", "Samba", "externaldrive.connected.to.line.below"), ("libssh2-1", "libssh2", "lock"), ("xz-utils", "XZ", "archivebox"), ("libexpat1", "Expat", "chevron.left.forwardslash.chevron.right"),
        ("libxml2", "libxml2", "chevron.left.forwardslash.chevron.right"), ("perl", "Perl", "chevron.left.forwardslash.chevron.right"), ("python3.11", "Python", "chevron.left.forwardslash.chevron.right"), ("python3.13", "Python", "chevron.left.forwardslash.chevron.right"),
        ("rsync", "rsync", "arrow.left.arrow.right"), ("wget", "wget", "arrow.down.to.line"), ("gpg", "GnuPG", "lock"), ("grub-efi-amd64", "GRUB, au démarrage", "power"),
        ("shim-signed", "Démarrage sécurisé", "power"), ("intel-microcode", "Microcode du processeur", "cpu"), ("amd64-microcode", "Microcode du processeur", "cpu"),
        ("pve-firmware", "Microprogrammes du matériel", "cpu"), ("zfsutils-linux", "ZFS", "internaldrive"), ("corosync", "Corosync, entre serveurs", "point.3.connected.trianglepath.dotted"),
        ("proxmox-firewall", "Pare-feu de Proxmox", "shield"), ("libpve-network-perl", "Réseaux virtuels de Proxmox", "network"), ("pve-ha-manager", "Haute disponibilité", "heart"),
        ("proxmox-backup-client", "Proxmox Backup", "archivebox"), ("nfs-common", "NFS", "externaldrive.connected.to.line.below"), ("chrony", "Mise à l’heure", "clock"),
        ("ca-certificates", "Autorités de certification", "checkmark.seal"), ("apt", "APT", "shippingbox"), ("util-linux", "Outils de base", "wrench.and.screwdriver"), ("e2fsprogs", "Outils ext4", "internaldrive"),
        ("tzdata", "Fuseaux horaires", "clock"), ("proxmox-archive-keyring", "Clés des sources de Proxmox", "key"), ("debian-archive-keyring", "Clés des sources de Debian", "key"),
        ("pve-docs", "Documentation de Proxmox", "book"), ("pve-i18n", "Traductions de Proxmox", "character.bubble"),
    ]

    init(_ family: UpdateFamily) {
        // A name that ends with a dash is that of every version of the same thing.
        let place = Self.known.firstIndex { known in family.packages.contains { known.package.hasSuffix("-") ? $0.isKernel && $0.name.hasPrefix(known.package) : $0.name == known.package } }
        (title, symbol, rank) = place.map { (Self.known[$0].title, Self.known[$0].symbol, $0) } ?? (family.lead.name, "shippingbox", Self.known.count)
    }
}

nonisolated extension UpdateFamily {
    var words: PackageWords { PackageWords(self) }

    /// What it is for whoever knows Linux.
    var detail: String {
        let isNamed = words.title == lead.name
        return packages.count == 1 && isNamed ? lead.summary : packages.map(\.name).joined(separator: ", ")
    }

    /// `1.10.0-3+b1 → 1.10.0-3+deb12u1`
    var step: String { [installed.map(\.short) ?? "Nouveau", lead.available.short].joined(separator: installed == nil ? "   " : " → ") }
}

nonisolated extension [UpdateFamily] {
    /// What matters most first.
    var byImportance: [UpdateFamily] { map { (family: $0, rank: $0.words.rank) }.sorted { ($0.rank, $0.family.id) < ($1.rank, $1.family.id) }.map(\.family) }
}

nonisolated extension DebianVersion {
    /// Without the number before the colon, which only serves dpkg.
    var short: String { text.replacing(/^[0-9]+:/, with: "") }
}

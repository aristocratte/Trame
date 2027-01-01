import Foundation
import ProxmoxKit

/// The systems Proxmox knows where to fetch for a container, as its catalogue gave them to `aris` on 30 December 2026: all its own, and the best known of the 116 of TurnKey.
nonisolated enum TemplateCatalog {
    struct Entry: Sendable {
        let template: ContainerTemplate
        /// `http://download.proxmox.com/images/system/debian-13-standard_13.6-1_amd64.tar.zst`
        let address: String
        /// Not in the catalogue. Exact for those `aris` has fetched, plausible for the others.
        let size: Int64
    }

    static let entries = proxmox + turnKey
    /// Sorted by name.
    static let templates = entries.map(\.template).sorted(using: KeyPathComparator(\.id, comparator: .localizedStandard))

    /// What `ostype` says of the system inside. Proxmox reads it there; here, a name that says nothing is taken for Debian.
    static func systemType(of file: String) -> String {
        types.first { file.hasPrefix($0.key) }?.value ?? "debian"
    }

    /// By the start of the name of the file: several systems are set up the same way.
    private static let types = [
        "almalinux": "centos", "alpine": "alpine", "archlinux": "archlinux", "centos": "centos", "debian": "debian", "devuan": "devuan", "fedora": "fedora",
        "gentoo": "gentoo", "nixos": "nixos", "openeuler": "openeuler", "opensuse": "opensuse", "proxmox": "debian", "rockylinux": "centos", "ubuntu": "ubuntu",
    ]

    /// File, system, title, description, megabytes.
    private static let proxmox = table("""
        debian-13-standard_13.6-1_amd64.tar.zst | debian-13 | Debian 13 Trixie (standard) | A small Debian Trixie system including all standard packages. | 129.954319
        debian-12-standard_12.12-1_amd64.tar.zst | debian-12 | Debian 12 Bookworm (standard) | A small Debian Bookworm system including all standard packages. | 123.731847
        debian-11-standard_11.7-1_amd64.tar.zst | debian-11 | Debian 11 Bullseye (standard) | A small Debian Bullseye system including all standard packages. | 121
        ubuntu-26.04-standard_26.04-1_amd64.tar.zst | ubuntu-26.04 | Ubuntu 26.04 Resolute (standard) | A small Ubuntu 26.04 Resolute Raccoon system including all standard packages. | 152
        ubuntu-24.04-standard_24.04-2_amd64.tar.zst | ubuntu-24.04 | Ubuntu 24.04 Noble (standard) | A small Ubuntu 24.04 Noble Numbat system including all standard packages. | 141.589318
        ubuntu-22.04-standard_22.04-1_amd64.tar.zst | ubuntu-22.04 | Ubuntu 22.04 Jammy (standard) | A small Ubuntu 22.04 Jammy Jellyfish system including all standard packages. | 130
        ubuntu-20.04-standard_20.04-1_amd64.tar.gz | ubuntu-20.04 | Ubuntu Focal (standard) | A small Ubuntu 20.04 Focal Fossa system including all standard packages. | 214
        ubuntu-18.04-standard_18.04.1-1_amd64.tar.gz | ubuntu-18.04 | Ubuntu Bionic (standard) | A small Ubuntu Bionic system including all standard packages. | 213
        alpine-3.23-default_20261105_amd64.tar.xz | alpine | LXC default image for alpine 3.23 (20261105) | | 3.4
        archlinux-base_20260420-1_amd64.tar.zst | archlinux | ArchLinux base image. | ArchLinux template with the 'base' group and the 'openssh' package installed. | 139
        fedora-43-default_20260115_amd64.tar.xz | fedora | LXC default image for fedora 43 (20260115) | | 84
        rockylinux-9-default_20240912_amd64.tar.xz | rockylinux | LXC default image for rockylinux 9 (20240912) | | 104
        almalinux-9-default_20240911_amd64.tar.xz | almalinux | LXC default image for almalinux 9 (20240911) | | 103
        centos-9-stream-default_20240828_amd64.tar.xz | centos | LXC default image for centos 9-stream (20240828) | | 101
        opensuse-15.6-default_20240910_amd64.tar.xz | opensuse | LXC default image for opensuse 15.6 (20240910) | | 47
        openeuler-25.03-default_20250507_amd64.tar.xz | openeuler | LXC default image for openeuler 25.03 (20250507) | | 98
        devuan-5.0-standard_5.0_amd64.tar.gz | devuan-5.0 | Devuan 5 (standard) | A small Devuan Daedalus system including a minimal set of essential packages. | 96
        gentoo-current-openrc_20250508_amd64.tar.xz | gentoo | LXC openrc image for gentoo current (20250508) | | 247
        proxmox-mail-gateway-9.1-standard_9.1-1_amd64.tar.zst | debian-13 | Proxmox Mail Gateway 9.1 | \(mailGateway) | 428
        proxmox-mail-gateway-8.2-standard_8.2-1_amd64.tar.zst | debian-12 | Proxmox Mail Gateway 8.2 | \(mailGateway) | 405
        """).map { line in
        let file = line[0], section = file.hasPrefix("proxmox") ? "mail" : "system"
        // `debian-13-standard`, `13.6-1`, `amd64.tar.zst`
        let parts = file.split(separator: "_").map(String.init)
        return Entry(
            template: ContainerTemplate(id: file, package: parts[0], version: parts[1], system: line[1], section: section, headline: line[2], details: line[3]),
            address: "http://download.proxmox.com/images/\(section)/\(file)", size: bytes(line[4])
        )
    }

    private static let mailGateway = "A full featured mail proxy for spam and virus filtering, optimized for container environment."

    /// Name, version, Debian under it, title, what it is, megabytes.
    private static let turnKey = table("""
        ansible | 19.1.3 | 13 | Ansible | Radically simple IT automation platform | 236
        bookstack | 19.1.1 | 13 | BookStack | Simple and Free Wiki Software | 318
        core | 19.1.1 | 13 | Core | Common Base for All Appliances | 212
        discourse | 19.1.1 | 13 | Discourse | | 912
        dokuwiki | 19.1.1 | 13 | DokuWiki | Documentation Wiki Platform | 251
        domain-controller | 19.1.1 | 13 | Domain Controller | Active Directory (DC) server | 289
        drupal11 | 19.1.3 | 13 | Drupal 11 | | 334
        fileserver | 19.1.1 | 13 | File Server | Simple Network Attached Storage | 296
        gameserver | 19.1.1 | 13 | Gameserver | Host your own game server | 262
        ghost | 17.1-1 | 11 | Ghost | A publishing platform for professional bloggers | 478
        gitea | 19.1.1 | 13 | Gitea | Git with a cup of tea | 305
        gitlab | 19.1.3 | 13 | GitLab | Self Hosted Git Management | 1492
        jenkins | 19.1.3 | 13 | Jenkins | Continuas Integration | 587
        lamp | 19.1.1 | 13 | LAMP Stack | Web Stack (MySQL) | 297
        mattermost | 19.1.1 | 13 | Mattermost | Open Source, self-hosted Slack-alternative | 521
        mediaserver | 19.1.1 | 13 | MediaServer | Simple Network Attached Media Storage | 468
        mediawiki | 19.1.1 | 13 | MediaWiki | Wikipedia's Wiki Engine | 341
        mongodb | 16.1-1 | 10 | MongoDB | NoSQL Database | 283
        moodle | 19.1.1 | 13 | Moodle | Course Management System | 402
        mysql | 19.1.1 | 13 | MySQL | Relational Database Management System | 278
        nextcloud | 19.1.1 | 13 | Nextcloud | Share files, music, calendar | 486
        nginx-php-fastcgi | 19.1.1 | 13 | Nginx PHP FastCGI Server | Includes Adminer and MySQL | 292
        nodejs | 19.1.1 | 13 | Node.js | Asynchronous JavaScript Framework | 271
        odoo | 19.1.1 | 13 | Odoo | Open Source ERP and CRM | 694
        openvpn | 19.1.1 | 13 | OpenVPN | Open Source VPN solution | 241
        owncloud | 19.1.1 | 13 | ownCloud | Share files, music, calendar | 449
        postgresql | 19.1.1 | 13 | PostgreSQL | Object-relational Database System | 284
        prestashop | 19.1.1 | 13 | PrestaShop | Easy to use online shop | 377
        redis | 19.1.1 | 13 | Redis | Open Source, In-memory Data Structure Store | 243
        syncthing | 19.1.1 | 13 | Syncthing | Open, trustworthy and decentralized file sync | 259
        torrentserver | 19.1.1 | 13 | Torrent Server | File Download and Sharing Server | 312
        wireguard | 19.1.1 | 13 | WireGuard | VPN solution | 238
        wordpress | 19.1.1 | 13 | WordPress | Blog Publishing Platform | 329
        zoneminder | 19.1.1 | 13 | Zoneminder | Video surveillance software system | 431
        """).map { line in
        // Those made for Debian 13 are named and packed in another way than the older ones.
        let isRecent = line[2] == "13"
        let (system, package, title) = ("debian-\(line[2])", "turnkey-\(line[0])", "TurnKey \(line[3])")
        let file = "\(system)-\(package)_\(line[1])" + (isRecent ? "-1_amd64.tar.zst" : "_amd64.tar.gz")
        return Entry(
            template: ContainerTemplate(
                id: file, package: package, version: line[1], system: system, section: "turnkeylinux", headline: title, details: line[4].isEmpty ? title : "\(title) - \(line[4])"
            ),
            address: "\(isRecent ? "https" : "http")://mirror.turnkeylinux.org/turnkeylinux/images/proxmox/\(file)", size: bytes(line[5])
        )
    }

    /// A line each, its values between bars.
    private static func table(_ text: String) -> [[String]] {
        text.split(separator: "\n").map { line in
            line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    private static func bytes(_ megabytes: String) -> Int64 { Int64(((Double(megabytes) ?? 0) * 1_000_000).rounded()) }
}

import Foundation
import ProxmoxKit

/// What any Proxmox VE 8.4 knows, whatever runs on it. Version 9 knows a little more.
nonisolated enum ProxmoxCatalog {
    /// All of them, whatever the host can really run.
    static let processorModels = words("""
        host kvm32 kvm64 max qemu32 qemu64 x86-64-v2 x86-64-v2-AES x86-64-v3 x86-64-v4
        486 pentium pentium2 pentium3 coreduo core2duo Conroe Penryn Nehalem Nehalem-IBRS Westmere Westmere-IBRS SandyBridge SandyBridge-IBRS
        IvyBridge IvyBridge-IBRS Haswell Haswell-IBRS Haswell-noTSX Haswell-noTSX-IBRS Broadwell Broadwell-IBRS Broadwell-noTSX Broadwell-noTSX-IBRS
        Skylake-Client Skylake-Client-IBRS Skylake-Client-noTSX-IBRS Skylake-Client-v4
        Skylake-Server Skylake-Server-IBRS Skylake-Server-noTSX-IBRS Skylake-Server-v4 Skylake-Server-v5
        Cascadelake-Server Cascadelake-Server-noTSX Cascadelake-Server-v2 Cascadelake-Server-v4 Cascadelake-Server-v5 Cooperlake Cooperlake-v2 KnightsMill
        Icelake-Client Icelake-Client-noTSX Icelake-Server Icelake-Server-noTSX Icelake-Server-v3 Icelake-Server-v4 Icelake-Server-v5 Icelake-Server-v6
        SapphireRapids SapphireRapids-v2 GraniteRapids
        athlon phenom Opteron_G1 Opteron_G2 Opteron_G3 Opteron_G4 Opteron_G5 EPYC EPYC-IBPB EPYC-v3 EPYC-v4
        EPYC-Rome EPYC-Rome-v2 EPYC-Rome-v3 EPYC-Rome-v4 EPYC-Milan EPYC-Milan-v2 EPYC-Genoa
        """).sorted(using: .localizedStandard)

    /// Those of QEMU 9.2, which runs on `aris`, newest first.
    static let chipsets = words("""
        9.2+pve1 9.2 9.1 9.0 8.2 8.1 8.0 7.2 7.1 7.0 6.2 6.1 6.0 5.2 5.1 5.0 4.2 4.1+pve2 4.1+pve1 4.1 4.0.1 4.0 3.1 3.0 2.12 2.11 2.10 2.9 2.8 2.7 2.6 2.5 2.4
        """).flatMap { version in ["pc-q35-\(version)", "pc-i440fx-\(version)"] }.filter { $0 != "pc-i440fx-4.0.1" }

    /// The one Proxmox settles on for a new Windows, which minds when it changes. `nil` when the choice was already that precise.
    static func pinned(_ chipset: String) -> String? {
        let family = chipset == "q35" ? "q35" : ["", "pc"].contains(chipset) ? "i440fx" : nil
        return family.flatMap { family in chipsets.first { $0.contains("-\(family)-") } }
    }

    static let macros = [
        "BGP": "Border Gateway Protocol traffic",
        "Ceph": "Ceph Storage Cluster traffic (Ceph Monitors, OSD & MDS Daemons)",
        "DHCPfwd": "Forwarded DHCP traffic",
        "DHCPv6": "DHCPv6 traffic",
        "DNS": "Domain Name System traffic (upd and tcp)",
        "FTP": "File Transfer Protocol",
        "Git": "Git distributed revision control traffic",
        "HTTP": "Hypertext Transfer Protocol (WWW)",
        "HTTPS": "Hypertext Transfer Protocol (WWW) over SSL",
        "IMAP": "Internet Message Access Protocol",
        "IMAPS": "Internet Message Access Protocol over SSL",
        "IPsec": "IPsec traffic",
        "LDAP": "Lightweight Directory Access Protocol traffic",
        "LDAPS": "Secure Lightweight Directory Access Protocol traffic",
        "MDNS": "Multicast DNS",
        "MSSQL": "Microsoft SQL Server",
        "Mail": "Mail traffic (SMTP, SMTPS, Submission)",
        "Munin": "Munin networked resource monitoring traffic",
        "MySQL": "MySQL server",
        "NTP": "Network Time Protocol (ntpd)",
        "NeighborDiscovery": "IPv6 neighbor solicitation, neighbor and router advertisement",
        "OpenVPN": "OpenVPN traffic",
        "PMG": "Proxmox Mail Gateway web interface",
        "POP3": "POP3 traffic",
        "Ping": "ICMP echo request",
        "PostgreSQL": "PostgreSQL server",
        "Printer": "Line Printer protocol printing",
        "RDP": "Microsoft Remote Desktop Protocol traffic",
        "Rsync": "Rsync server",
        "SMB": "Microsoft SMB traffic",
        "SMTP": "Simple Mail Transfer Protocol",
        "SNMP": "Simple Network Management Protocol",
        "SPICEproxy": "Proxmox VE SPICE display proxy traffic",
        "SSH": "Secure shell traffic",
        "Syslog": "Syslog protocol (RFC 5424) traffic",
        "TFTP": "Trivial File Transfer Protocol traffic",
        "VNC": "VNC traffic for VNC display's 0 - 99",
        "Web": "WWW traffic (HTTP and HTTPS)",
    ].map(FirewallMacro.init).sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard))

    // Roles

    /// Those Proxmox comes with, made as it makes them: each area has its administrators and its users.
    static let roles: [AccessRole] = {
        var roles: [String: Set<String>] = ["NoAccess": [], "PVETemplateUser": ["VM.Audit", "VM.Clone"], "Administrator": ["Permissions.Modify"]]
        for area in areas {
            let (admin, user, audit) = (Set(words(area.admin)), Set(words(area.user)), Set(words(area.audit)))
            roles["PVE\(area.name)Admin"] = admin.union(user).union(audit)
            if !user.isEmpty { roles["PVE\(area.name)User"] = user.union(audit) }
            roles["PVEAdmin", default: []].formUnion(admin.union(user).union(audit))
            roles["PVEAuditor", default: []].formUnion(audit)
            roles["Administrator", default: []].formUnion(admin.union(user).union(audit).union(words(area.root)))
        }
        roles["PVEAdmin"]?.remove("Mapping.Modify")
        return roles.map { AccessRole(name: $0.key, privileges: $0.value.sorted()) }.sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard))
    }()

    /// Who may do what, from those who only look to the one who may do everything.
    private static let areas: [(name: String, audit: String, user: String, admin: String, root: String)] = [
        (
            "VM", "VM.Audit", "VM.Backup VM.Config.CDROM VM.Config.Cloudinit VM.Console VM.PowerMgmt",
            """
            VM.Allocate VM.Clone VM.Config.CPU VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options \
            VM.Migrate VM.Monitor VM.Snapshot VM.Snapshot.Rollback
            """, ""
        ),
        ("Sys", "Sys.Audit", "", "Sys.Console Sys.Syslog", "Sys.AccessNetwork Sys.Incoming Sys.Modify Sys.PowerMgmt"),
        ("Datastore", "Datastore.Audit", "Datastore.AllocateSpace", "Datastore.Allocate Datastore.AllocateTemplate", ""),
        ("SDN", "SDN.Audit", "SDN.Use", "SDN.Allocate", ""),
        ("User", "", "", "Group.Allocate Realm.AllocateUser User.Modify", "Realm.Allocate"),
        ("Pool", "Pool.Audit", "Pool.Audit", "Pool.Allocate", ""),
        ("Mapping", "Mapping.Audit", "Mapping.Use", "Mapping.Modify", ""),
    ]

    fileprivate static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }
}

// The options of a machine.

nonisolated extension ProxmoxCatalog {
    /// Turns down options that do not exist and values that make no sense, before anything else is looked at.
    static func check(_ change: ConfigurationChange, for kind: Machine.Kind) throws(ProxmoxError) {
        for option in change.removals.sorted() where !knows(option, in: kind) { throw .invalid("delete", "unknown option '\(option)'") }
        let faults = faults(in: change, for: kind)
        if !faults.isEmpty { throw .invalid(faults) }
    }

    /// What is wrong with each option by itself.
    static func faults(in change: ConfigurationChange, for kind: Machine.Kind) -> [String: String] {
        change.values.reduce(into: [:]) { faults, option in
            faults[option.key] = knows(option.key, in: kind)
                ? fault(in: option.value, of: option.key, kind) : "property is not defined in schema and the schema does not allow additional properties"
        }
    }

    static func fault(inNumber id: Machine.ID) -> String? {
        id < 100 ? "value must have a minimum value of 100" : id > 999_999_999 ? "value must have a maximum value of 999999999" : nil
    }

    private static func knows(_ option: String, in kind: Machine.Kind) -> Bool {
        let family = option.prefix { !$0.isNumber }
        if let limit = (kind == .container ? containerSlots : virtualMachineSlots)[String(family)], let index = Int(option.dropFirst(family.count)) { return index < limit }
        return (kind == .container ? containerOptions : virtualMachineOptions).contains(option)
    }

    private static func fault(in value: String, of option: String, _ kind: Machine.Kind) -> String? {
        let amount = Int(value.prefix { $0 != "," }.trimmingPrefix("current="))
        return switch option {
        case "name", "hostname": isHostName(value) ? nil : "invalid format - value does not look like a valid DNS name"
        case "cores", "sockets", "vcpus": (amount ?? 0) < 1 ? "value must have a minimum value of 1" : nil
        case "memory" where (amount ?? 0) < 16:
            // One value among several for a virtual machine.
            (kind == .container ? "" : "invalid format - format error\nmemory.current: ") + "value must have a minimum value of 16"
        case "tags": value.split(separator: ";").contains { $0.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_+.\-]*/) == nil } ? "invalid format - invalid characters in tag" : nil
        default: nil
        }
    }

    static func isHostName(_ text: String) -> Bool {
        text.wholeMatch(of: /([A-Za-z0-9]([A-Za-z0-9\-]*[A-Za-z0-9])?\.)*[A-Za-z0-9]([A-Za-z0-9\-]*[A-Za-z0-9])?/) != nil
    }

    private static let containerOptions = Set(words("""
        arch cmode console cores cpulimit cpuunits debug description features hookscript hostname lock memory nameserver onboot ostype protection rootfs
        searchdomain startup swap tags template timezone tty unprivileged
        """))
    private static let containerSlots = ["dev": 256, "mp": 256, "net": 32, "unused": 256]

    private static let virtualMachineOptions = Set(words("""
        acpi affinity agent amd-sev arch args audio0 autostart balloon bios boot bootdisk cicustom cipassword citype ciupgrade ciuser cores cpu cpulimit cpuunits
        description efidisk0 freeze hookscript hotplug hugepages ivshmem keephugepages keyboard kvm localtime lock machine memory migrate_downtime migrate_speed
        name nameserver numa onboot ostype protection reboot rng0 scsihw searchdomain shares smbios1 sockets spice_enhancements sshkeys startdate startup tablet
        tags tdf template tpmstate0 vcpus vga vmgenid vmstatestorage watchdog
        """))
    private static let virtualMachineSlots = [
        "hostpci": 16, "ide": 4, "ipconfig": 32, "net": 32, "numa": 8, "parallel": 3, "sata": 6, "scsi": 31, "serial": 4, "unused": 256, "usb": 14,
        "virtio": 16, "virtiofs": 10,
    ]
}

nonisolated extension ProxmoxError {
    /// How Proxmox turns down the values it has been sent.
    static func invalid(_ reasons: [String: String]) -> ProxmoxError {
        .rejected((["Parameter verification failed."] + reasons.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }).joined(separator: "\n"))
    }

    static func invalid(_ parameter: String, _ reason: String) -> ProxmoxError { invalid([parameter: reason]) }
}

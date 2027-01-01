import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct KnownSystemTests {
    @Test(arguments: [
        // Templates, as Proxmox names them.
        ("debian-13-standard_13.6-1_amd64.tar.zst", "Debian 13", "13"),
        ("ubuntu-24.04-standard_24.04-2_amd64.tar.zst", "Ubuntu 24.04", "24.04"),
        ("alpine-3.23-default_20261105_amd64.tar.xz", "Alpine 3.23", "3.23"),
        ("fedora-43-default_20260115_amd64.tar.xz", "Fedora 43", "43"),
        ("archlinux-base_20260420-1_amd64.tar.zst", "Arch Linux", nil),
        ("almalinux-9-default_20240911_amd64.tar.xz", "AlmaLinux 9", "9"),
        ("centos-9-stream-default_20240828_amd64.tar.xz", "CentOS Stream 9", "9"),
        ("rockylinux-9-default_20240912_amd64.tar.xz", "Rocky Linux 9", "9"),
        ("opensuse-15.6-default_20240910_amd64.tar.xz", "openSUSE 15.6", "15.6"),
        ("gentoo-current-openrc_20250508_amd64.tar.xz", "Gentoo", nil),
        ("proxmox-mail-gateway-9.1-standard_9.1-1_amd64.tar.zst", "Proxmox Mail Gateway 9.1", "9.1"),
        ("nixos-image-lxc-proxmox-25.11.20251201.abcdef-x86_64-linux.tar.xz", "NixOS 25.11", "25.11"),
        // Installers, each in its own way.
        ("debian-12.8.0-amd64-netinst.iso", "Debian 12.8", "12.8"),
        ("debian-live-13.6.0-amd64-gnome.iso", "Debian 13.6", "13.6"),
        ("ubuntu-22.04.5-live-server-amd64.iso", "Ubuntu 22.04.5", "22.04"),
        ("kali-linux.iso", "Kali Linux", nil),
        ("kali-linux-2026.3-installer-amd64.iso", "Kali Linux 2026.3", "2026.3"),
        ("Fedora-Server-dvd-x86_64-43-1.6.iso", "Fedora 43", "43"),
        ("Fedora-Workstation-Live-43-1.6.x86_64.iso", "Fedora 43", "43"),
        ("Rocky-9.5-x86_64-minimal.iso", "Rocky Linux 9.5", "9.5"),
        ("AlmaLinux-9.5-x86_64-dvd.iso", "AlmaLinux 9.5", "9.5"),
        ("alpine-virt-3.23.0-x86_64.iso", "Alpine 3.23", "3.23"),
        ("archlinux-2026.12.01-x86_64.iso", "Arch Linux 2026.12.01", "2026.12"),
        ("nixos-minimal-25.05.806192.10d7f8d34e5e-x86_64-linux.iso", "NixOS 25.05", "25.05"),
        ("openSUSE-Tumbleweed-DVD-x86_64-Current.iso", "openSUSE Tumbleweed", nil),
        ("debian-testing-amd64-DVD-1.iso", "Debian", nil),
        ("linuxmint-22.1-cinnamon-64bit.iso", "Linux Mint 22.1", "22.1"),
        ("proxmox-ve_9.1-1.iso", "Proxmox VE 9.1", "9.1"),
        ("proxmox-backup-server_4.1-1.iso", "Proxmox Backup Server 4.1", "4.1"),
        ("TrueNAS-SCALE-25.04.2.iso", "TrueNAS 25.04.2", "25.04"),
        ("OPNsense-26.7-dvd-amd64.iso", "OPNsense 26.7", "26.7"),
        ("FreeBSD-14.2-RELEASE-amd64-disc1.iso", "FreeBSD 14.2", "14.2"),
        ("VMware-VMvisor-Installer-8.0U3-24022510.x86_64.iso", "VMware ESXi 8.0", "8.0"),
        ("debian12.iso", "Debian 12", "12"),
    ])
    func `the name of a file says which system it holds, and in which version`(file: String, title: String, version: String?) {
        let system = KnownSystem(file: file)
        #expect(system.title == title)
        #expect(system.version == version)
    }

    @Test(arguments: [
        ("Win11_25H2_French_x64.iso", "Windows 11", "win11", "25H2"),
        ("Win10_22H2_French_x64v1.iso", "Windows 10", "win10", "22H2"),
        ("fr-fr_windows_11_consumer_editions_version_24h2_x64_dvd_7a8e5a29.iso", "Windows 11", "win11", "24H2"),
        ("windows_server_2022_eval.iso", "Windows Server 2022", "win11", nil),
        ("fr_windows_server_2019_x64_dvd_4cb967d8.iso", "Windows Server 2019", "win10", nil),
        // Microsoft's own trials only say their build.
        ("26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso", "Windows Server 2025", "win11", nil),
        ("26100.1742.240906-0331.ge_release_svc_refresh_CLIENTENTERPRISEEVAL_OEMRET_x64FRE_en-us.iso", "Windows 11", "win11", nil),
        ("X23-81951_26100.1742.240906-0331.ge_release_svc_refresh_CLIENT_ENTERPRISES_OEM_x64FRE_en-us.iso", "Windows 11", "win11", nil),
        ("SW_DVD9_Win_Pro_11_24H2_64BIT_French_Pro_Ent_EDU_N_MLF_X23-69812.ISO", "Windows 11", "win11", "24H2"),
        ("SERVER_EVAL_x64FRE_en-us.iso", "Windows Server", "win11", nil),
    ] as [(String, String, String, String?)])
    func `Windows is known under all the names Microsoft gives it`(file: String, title: String, guest: String, edition: String?) {
        let system = KnownSystem(file: file)
        #expect(system.title == title)
        #expect(system.guest == guest)
        #expect(system.edition == edition)
        #expect(system.isWindows && system.hardware == .ordinary)
    }

    @Test(arguments: [
        ("ubuntu-24.04.1-desktop-amd64.iso", "l26"), ("OPNsense-26.7-dvd-amd64.iso", "other"), ("FreeBSD-14.2-RELEASE-amd64-dvd1.iso", "other"),
        ("TrueNAS-SCALE-25.04.2.iso", "l26"), ("TrueNAS-13.3-RELEASE.iso", "other"), ("omnios-r151052.iso", "solaris"),
    ])
    func `Proxmox is told what kind of system it is`(file: String, guest: String) {
        #expect(KnownSystem(file: file).guest == guest)
    }

    @Test(arguments: ["noble-live-server-amd64.iso", "mon-image_2_amd64.tar.gz", "netboot.xyz.iso"])
    func `a file nobody knows keeps its name`(file: String) {
        let system = KnownSystem(file: file)
        #expect(system.title == file)
        #expect(system.version == nil)
    }

    @Test(arguments: [
        ("debian-13-turnkey-wordpress_19.1.1-1_amd64.tar.zst", "WordPress"), ("debian-13-turnkey-snipe-it_19.1.1-1_amd64.tar.zst", "Snipe-IT"),
        ("debian-13-turnkey-drupal10_19.0.5_amd64.tar.gz", "Drupal 10"), ("turnkey-nextcloud-18.1-bookworm-amd64.iso", "Nextcloud"),
        // One that came after this list.
        ("debian-14-turnkey-new-thing_20.0-1_amd64.tar.zst", "New Thing"),
    ])
    func `an application goes by its own name, not by that of the system under it`(file: String, title: String) {
        let system = KnownSystem(file: file)
        #expect(system.title == title)
        #expect(system.application != nil)
    }

    @Test func `two of the same version are told apart by what differs`() {
        let images = ["debian-13-standard_13.1-2_amd64.tar.zst", "debian-13-standard_13.6-1_amd64.tar.zst", "debian-12-standard_12.12-1_amd64.tar.zst"].map(KnownSystem.init(file:))
        #expect(images.map { $0.nuance(among: images) } == ["13.1", "13.6", nil])
        let editions = ["ubuntu-24.04.1-desktop-amd64.iso", "ubuntu-24.04.1-live-server-amd64.iso"].map(KnownSystem.init(file:))
        #expect(editions.map { $0.nuance(among: editions) } == ["Bureau", "Serveur"])
        let releases = ["ubuntu-24.04.1-live-server-amd64.iso", "ubuntu-24.04.3-live-server-amd64.iso"].map(KnownSystem.init(file:))
        #expect(releases.map { $0.nuance(among: releases) } == ["24.04.1", "24.04.3"])
    }

    @Test func `a system without versions says when its image was made`() {
        #expect(KnownSystem(file: "archlinux-base_20260420-1_amd64.tar.zst").month == "avr. 2026")
        #expect(KnownSystem(file: "debian-13-standard_13.6-1_amd64.tar.zst").month == nil)
    }

    @Test func `the source of a machine has a title, fetched or not`() throws {
        #expect(SystemSource.stored("local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst").title == "Debian 13")
        let address = try #require(URL(string: "https://exemple.org/ubuntu-22.04.5-live-server-amd64.iso"))
        let installer = RemoteFile(address: address, name: address.lastPathComponent, size: 1)
        #expect(SystemSource.download(.installer(installer), to: .shelf("local")).title == "Ubuntu 22.04.5")
        #expect(SystemSource.stored("local:iso/maison.iso").title == "maison.iso")
    }
}

struct SystemShelfTests {
    /// What the owner's server held on 30 December.
    private let templates = [
        "debian-12-standard_12.12-1_amd64.tar.zst", "ubuntu-24.04-standard_24.04-2_amd64.tar.zst", "debian-13-standard_13.6-1_amd64.tar.zst",
    ]
    private let catalogue = [
        "debian-11-standard_11.7-1_amd64.tar.zst", "debian-12-standard_12.12-1_amd64.tar.zst", "debian-13-standard_13.6-1_amd64.tar.zst",
        "ubuntu-24.04-standard_24.04-2_amd64.tar.zst", "ubuntu-26.04-standard_26.04-1_amd64.tar.zst", "alpine-3.23-default_20261105_amd64.tar.xz",
        "archlinux-base_20260420-1_amd64.tar.zst", "fedora-43-default_20260115_amd64.tar.xz", "rockylinux-9-default_20240912_amd64.tar.xz",
        "debian-13-turnkey-wordpress_19.1.1-1_amd64.tar.zst",
    ].map(ContainerTemplate.named)

    private func shelf(_ files: [String], _ kind: Machine.Kind = .container) -> SystemShelf {
        SystemShelf(kind, volumes: files.enumerated().map { .system($1, day: $0) }, catalogue: catalogue, storage: .shelf("local"))
    }

    @Test func `the cards start with the newest of each system the host has, then the usual ones it can fetch`() {
        let shown = shelf(templates).shown(7, with: [])
        #expect(shown.map(\.system.title) == ["Debian 13", "Ubuntu 24.04", "Debian 12", "Ubuntu 26.04", "Alpine 3.23", "Fedora 43", "Arch Linux"])
        #expect(shown.map(\.isStored) == [true, true, true, false, false, false, false])
    }

    @Test func `there are never more cards than places`() {
        #expect(shelf(templates).shown(4, with: []).map(\.system.title) == ["Debian 13", "Ubuntu 24.04", "Debian 12", "Ubuntu 26.04"])
    }

    @Test func `what comes from the catalogue takes the last place`() throws {
        let shelf = shelf(templates)
        let wordpress = try #require(shelf.fetchable.first { $0.system.name == "WordPress" })
        #expect(shelf.shown(7, with: [wordpress]).map(\.system.title).suffix(2) == ["Fedora 43", "WordPress"])
        // Once another one is chosen, it does not lose its place to it.
        let debian = try #require(shelf.stored.first)
        #expect(shelf.shown(7, with: [debian, wordpress]).last == wordpress)
        #expect(shelf.shown(7, with: [debian]).last?.system.name == "Arch Linux")
    }

    @Test func `what has been fetched is no longer offered to be`() {
        let shelf = shelf(templates)
        #expect(!shelf.fetchable.contains { $0.system.title == "Debian 13" })
        #expect(shelf.all.filter { $0.system.title == "Debian 13" }.map(\.isStored) == [true])
    }

    @Test func `a machine starts from the newest Debian, then from the last system added, then from the Debian of the catalogue`() {
        #expect(shelf(templates).usual?.system.title == "Debian 13")
        #expect(shelf(["alpine-3.21-default_20241217_amd64.tar.xz", "fedora-43-default_20260115_amd64.tar.xz"]).usual?.system.title == "Fedora 43")
        #expect(shelf([]).usual?.id == "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst")
        #expect(shelf([]).usual?.isStored == false)
        // An application is there for one thing: nobody starts from it by accident.
        #expect(shelf(["debian-12-turnkey-nextcloud_18.1-1_amd64.tar.gz"]).usual?.system.title == "Debian 13")
    }

    @Test func `the drivers of Windows are no system`() {
        let shelf = shelf(["virtio-win-0.1.285.iso", "Win11_25H2_French_x64.iso"], .virtualMachine)
        #expect(shelf.stored.map(\.system.title) == ["Windows 11"])
        #expect(shelf.fetchable.isEmpty)
        #expect(SystemShelf(.virtualMachine, volumes: [], catalogue: [], storage: nil).usual == nil)
    }

    @Test func `without a storage that takes templates, nothing can be fetched`() {
        #expect(SystemShelf(.container, volumes: [], catalogue: catalogue, storage: nil).all.isEmpty)
    }
}

struct StartingOptionsTests {
    private let host = StartingOptions(storage: .shelf("local-lvm", free: 100), bridge: "vmbr0")

    @Test func `a container is ready but for its name`() {
        let options = host.container(KnownSystem(file: "debian-13-standard_13.6-1_amd64.tar.zst"))
        #expect(options.options == [
            "cores": "1", "rootfs": "local-lvm:8", "net0": "name=eth0,bridge=vmbr0,firewall=1,ip=dhcp", "unprivileged": "1", "features": "nesting=1",
            "cmode": "shell", "timezone": "host", "onboot": "1",
        ])
        // Proxmox gives as much when nothing is said.
        #expect(options[.memory] == 512 << 20)
        #expect(options[.swap] == 512 << 20)
    }

    @Test func `an application gets the memory it needs`() {
        #expect(host.container(KnownSystem(file: "debian-13-turnkey-wordpress_19.1.1-1_amd64.tar.zst"))[.memory] == 1 << 30)
        #expect(host.container(KnownSystem(file: "debian-13-turnkey-gitlab_19.1.3-1_amd64.tar.zst"))[.memory] == 4 << 30)
    }

    @Test func `a virtual machine starts on its installer as long as its disk is empty`() {
        let options = host.virtualMachine(KnownSystem(file: "debian-12.8.0-amd64-netinst.iso"), installer: "local:iso/debian-12.8.0-amd64-netinst.iso")
        #expect(options.options == [
            "ostype": "l26", "cpu": "host", "cores": "2", "memory": "2048", "scsihw": "virtio-scsi-single", "scsi0": "local-lvm:32,discard=on,iothread=1",
            "ide2": "local:iso/debian-12.8.0-amd64-netinst.iso,media=cdrom", "net0": "virtio,bridge=vmbr0,firewall=1", "boot": "order=scsi0;ide2;net0", "onboot": "1",
        ])
        #expect(!options[.usesGuestAgent])
    }

    @Test func `without an installer, there is no drive either`() {
        let options = host.virtualMachine(KnownSystem(name: "Linux"), installer: nil)
        #expect(options["ide2"] == nil)
        #expect(options[.bootDevices] == ["scsi0", "net0"])
    }

    @Test func `in a cluster, the processor is one that every host can be`() {
        var host = host
        host.isInCluster = true
        #expect(host.virtualMachine(KnownSystem(name: "Linux"), installer: nil)[.processorModel] == "x86-64-v2-AES")
    }

    @Test func `Windows 11 gets all its installer asks for, on hardware it knows without a driver`() {
        let options = host.virtualMachine(KnownSystem(file: "Win11_25H2_French_x64.iso"), installer: "local:iso/Win11_25H2_French_x64.iso")
        #expect(options.options == [
            "ostype": "win11", "cpu": "host", "cores": "2", "memory": "4096", "scsihw": "virtio-scsi-single", "sata0": "local-lvm:64,discard=on",
            "ide2": "local:iso/Win11_25H2_French_x64.iso,media=cdrom", "net0": "e1000e,bridge=vmbr0,firewall=1", "boot": "order=sata0;ide2;net0", "onboot": "1",
            "machine": "q35", "bios": "ovmf", "efidisk0": "local-lvm:1,efitype=4m,pre-enrolled-keys=1", "tpmstate0": "local-lvm:1,version=v2.0",
        ])
    }

    @Test func `with the disc of drivers at hand, Windows gets it and VirtIO`() {
        var host = host
        host.drivers = "local:iso/virtio-win-0.1.285.iso"
        let options = host.virtualMachine(KnownSystem(file: "Win11_25H2_French_x64.iso"), installer: "local:iso/Win11_25H2_French_x64.iso")
        #expect(options["scsi0"] == "local-lvm:64,discard=on,iothread=1")
        #expect(options["ide0"] == "local:iso/virtio-win-0.1.285.iso,media=cdrom")
        #expect(options[.cardModel(of: "net0")] == "virtio")
        #expect(options[.bootDevices] == ["scsi0", "ide2", "ide0", "net0"])
        // They are of no use to anybody else.
        #expect(host.virtualMachine(KnownSystem(file: "kali-linux.iso"), installer: "local:iso/kali-linux.iso")["ide0"] == nil)
    }

    @Test func `an old Windows gets a disk and a card of its time`() {
        var host = host
        host.drivers = "local:iso/virtio-win-0.1.285.iso"
        let options = host.virtualMachine(KnownSystem(file: "windows_xp_sp3.iso"), installer: "local:iso/windows_xp_sp3.iso")
        #expect(options[.system] == "wxp")
        #expect(options["ide0"] == "local-lvm:64,discard=on")
        #expect(options[.cardModel(of: "net0")] == "rtl8139")
        #expect(options[.bootDevices] == ["ide0", "ide2", "net0"])
        #expect(options["bios"] == nil)
    }

    @Test func `nothing is proposed that the host does not have`() {
        let bare = StartingOptions()
        let container = bare.container(KnownSystem(file: "debian-13-standard_13.6-1_amd64.tar.zst"))
        #expect(container["rootfs"] == nil && container["net0"] == nil)
        let machine = bare.virtualMachine(KnownSystem(file: "Win11_25H2_French_x64.iso"), installer: nil)
        #expect(machine.disks.isEmpty && machine["net0"] == nil && machine["boot"] == nil)
    }

    @Test func `a disk is never larger than the room there is`() {
        let host = StartingOptions(storage: .shelf("local-lvm", free: 5), bridge: nil)
        #expect(host.container(KnownSystem(name: "Debian"))["rootfs"] == "local-lvm:5")
        #expect(StartingOptions(storage: .shelf("local-lvm", free: 0)).container(KnownSystem(name: "Debian"))["rootfs"] == nil)
    }
}

struct InstallerAddressTests {
    @Test(arguments: [
        ("https://cdimage.debian.org/debian-13.6.0-amd64-netinst.iso", "https://cdimage.debian.org/debian-13.6.0-amd64-netinst.iso"),
        ("  HTTPS://exemple.org/a.iso\n", "https://exemple.org/a.iso"), ("exemple.org/a.iso", "https://exemple.org/a.iso"), ("http://nas/iso/a.iso", "http://nas/iso/a.iso"),
    ])
    func `an address is read as people paste it`(typed: String, address: String) {
        #expect(InstallerAddress(typed)?.url.absoluteString == address)
        #expect(InstallerAddress.check(typed) == .valid)
    }

    @Test(arguments: ["https://", "https://exemple.org", "debian", "ftp://exemple.org/a.iso", "magnet:?xt=urn:btih:abc"])
    func `the server is not asked about what leads nowhere`(typed: String) {
        #expect(InstallerAddress(typed) == nil)
        #expect(InstallerAddress.check(typed) != .valid)
    }

    @Test func `another protocol will never do, half an address may`() {
        if case .wrong = InstallerAddress.check("ftp://exemple.org/a.iso") {} else { Issue.record("ftp") }
        if case .unfinished = InstallerAddress.check("https://exemple.org") {} else { Issue.record("half") }
        #expect(InstallerAddress.check("  ") == .empty)
    }

    private func read(_ typed: String, _ answer: @escaping @Sendable (URL) throws(ProxmoxError) -> RemoteFile) async throws -> Reading<RemoteFile> {
        try await #require(InstallerAddress(typed)).read { url throws(ProxmoxError) in try answer(url) }
    }

    @Test func `an installer is taken as the server names it`() async throws {
        let reading = try await read("https://exemple.org/dernier") { .init(address: $0, name: "debian-13.6.0-amd64-netinst.iso", size: 7) }
        #expect(reading.value?.name == "debian-13.6.0-amd64-netinst.iso")
        #expect(reading.value?.size == 7)
    }

    @Test func `the name is found in the address when the site gives another`() async throws {
        let reading = try await read("https://sourceforge.net/files/clonezilla-live-3.2.0-5-amd64.iso/download") { .init(address: $0, name: "download", size: 7) }
        #expect(reading.value?.name == "clonezilla-live-3.2.0-5-amd64.iso")
        #expect(reading.value?.address.absoluteString.hasSuffix("/download") == true)
    }

    @Test func `a site that only answers to those who fetch is given a chance`() async throws {
        let reading = try await read("https://exemple.org/a.iso") { _ throws(ProxmoxError) in throw .rejected("invalid server response: '405 Method Not Allowed'") }
        #expect(reading.value?.name == "a.iso")
        #expect(reading.value?.size == nil)
    }

    @Test(arguments: [
        ("debian-13-generic-amd64.qcow2", "debian-13-generic-amd64.qcow2 n’est pas un installeur\u{00A0}: il faut un fichier .iso ou .img"),
        ("distrib", "Cette adresse mène à une page, pas à un fichier .iso ou .img"),
    ])
    func `what is not an installer is said so before anything is fetched`(name: String, words: String) async throws {
        let reading = try await read("https://exemple.org/\(name)") { .init(address: $0, name: name, size: 7) }
        #expect(reading.failure == words)
    }

    @Test(arguments: [
        ("404 Not Found", "Il n’y a rien à cette adresse"), ("403 Forbidden", "exemple.org refuse de donner ce fichier"),
        ("500 Can't connect to exemple.org:443 (Name or service not known)", "Le serveur n’arrive pas à joindre exemple.org"),
        ("503 Service Unavailable", "exemple.org répond «\u{00A0}503 Service Unavailable\u{00A0}»"),
    ])
    func `a refusal is told in plain words`(status: String, words: String) async throws {
        let reading = try await read("https://exemple.org/a.iso") { _ throws(ProxmoxError) in throw .rejected("invalid server response: '\(status)'") }
        #expect(reading.failure == words)
    }
}

struct SystemStockTests {
    private let catalogue = Reading.ready(["debian-13-standard_13.6-1_amd64.tar.zst", "alpine-3.23-default_20261105_amd64.tar.xz"].map(ContainerTemplate.named))

    @Test func `the files of a host are what its machines can start from`() {
        let files = ["debian-13-standard_13.6-1_amd64.tar.zst", "virtio-win-0.1.271.iso", "virtio-win-0.1.285.iso", "kali-linux.iso"].map { Volume.system($0) }
        let stock = SystemStock("pve", files: files, catalogue: catalogue, storages: [.shelf("local")], bridge: "vmbr0")
        #expect(stock[.container].stored.map(\.system.title) == ["Debian 13"])
        #expect(stock[.container].fetchable.map(\.system.title) == ["Alpine 3.23"])
        #expect(stock[.virtualMachine].stored.map(\.system.title) == ["Kali Linux"])
        #expect(stock.drivers == "local:iso/virtio-win-0.1.285.iso")
        #expect(stock.obstacle == nil)
    }

    @Test func `what is fetched goes where there is the most room, among those that answer`() {
        let storages: [Storage] = [.shelf("local", free: 10), .shelf("nas", free: 900)]
        let stock = SystemStock("pve", files: [], catalogue: catalogue, storages: storages, bridge: nil)
        #expect(stock[.container].fetchable.allSatisfy { $0.id.hasPrefix("nas:") })
        let silent = SystemStock("pve", files: [], catalogue: catalogue, storages: storages, bridge: nil, silences: ["nas": "mount error"])
        #expect(silent[.container].fetchable.allSatisfy { $0.id.hasPrefix("local:") })
    }

    @Test func `it says why nothing can be fetched`() {
        func obstacle(_ catalogue: Reading<[ContainerTemplate]>, _ storages: [Storage] = [.shelf("local")]) -> String? {
            SystemStock("pve", files: [], catalogue: catalogue, storages: storages, bridge: nil).obstacle
        }
        #expect(obstacle(catalogue, []) == "Aucun stockage n’accepte de modèles de conteneur")
        #expect(obstacle(.ready([])) == "Le catalogue du serveur est vide\u{00A0}: Proxmox le remplit chaque nuit")
        #expect(obstacle(.failed("Délai dépassé.")) == "Délai dépassé.")
    }

    private final class Published { var stocks: [SystemStock] = [] }

    /// - Parameter slow: answers long after the others.
    private func read(silent: String? = nil, slow: String? = nil) async -> [SystemStock] {
        let published = Published()
        await SystemStock.read(
            of: "pve", on: [.shelf("local"), .shelf("nas")], patience: slow == nil ? .seconds(60) : .milliseconds(50),
            files: { storage async throws(ProxmoxError) in
                if storage.name == silent { throw .rejected("mount error") }
                if storage.name == slow { try? await Task.sleep(for: .milliseconds(400)) }
                return [.system(storage.name == "nas" ? "debian-12.8.0-amd64-netinst.iso" : "kali-linux.iso", on: storage.name)]
            },
            catalogue: { [] }, bridge: { "vmbr0" }
        ) { published.stocks.append($0) }
        return published.stocks
    }

    @Test(.timeLimit(.minutes(1))) func `everything is asked at once, and given as a whole`() async {
        let stocks = await read()
        #expect(stocks.map(\.isWhole) == [true])
        #expect(stocks.first?[.virtualMachine].stored.map(\.system.name) == ["Debian", "Kali Linux"])
        #expect(stocks.first?.bridge == "vmbr0")
    }

    @Test(.timeLimit(.minutes(1))) func `a storage that fails does not hide the others`() async {
        let stocks = await read(silent: "nas")
        #expect(stocks.map(\.silences) == [["nas": "mount error"]])
        #expect(stocks.first?[.virtualMachine].stored.map(\.system.name) == ["Kali Linux"])
    }

    @Test(.timeLimit(.minutes(1))) func `a slow storage does not hold the others back`() async {
        let stocks = await read(slow: "nas")
        #expect(stocks.map(\.isWhole) == [false, true])
        #expect(stocks.map { $0[.virtualMachine].stored.map(\.system.name) } == [["Kali Linux"], ["Debian", "Kali Linux"]])
    }
}

private nonisolated extension Reading {
    var failure: String? { if case .failed(let reason) = self { reason } else { nil } }
}

private nonisolated extension ContainerTemplate {
    static func named(_ file: String) -> ContainerTemplate {
        ContainerTemplate(id: file, package: String(file.prefix { $0 != "_" }), version: "", system: "", section: "system", headline: "", details: "")
    }
}

private nonisolated extension Volume {
    static func system(_ file: String, day: Int = 0, on storage: String = "local") -> Volume {
        let isInstaller = file.hasSuffix(".iso")
        return Volume(
            id: "\(storage):\(isInstaller ? "iso" : "vztmpl")/\(file)", kind: isInstaller ? .installer : .containerTemplate, size: 1,
            createdAt: Date(timeIntervalSince1970: Double(day) * 86_400), machine: nil, notes: nil, isProtected: false
        )
    }
}

private nonisolated extension Storage {
    /// Free space in GiB.
    static func shelf(_ name: String, free: Int64 = 100) -> Storage {
        Storage(id: "pve/\(name)", name: name, node: "pve", isShared: false, usage: Usage(used: 0, total: free << 30), accepts: [.containerTemplate, .installer, .containerDisk, .virtualMachineDisk])
    }
}

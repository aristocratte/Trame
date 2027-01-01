import Foundation
import ProxmoxKit

/// What `aris` answered on 27 December 2026 at 17:35.
nonisolated enum RecordedServer {
    static let node = "aris"
    static let date = Date(timeIntervalSince1970: 1_798_410_900)

    /// - Parameter more: storages the server does not have, to try what takes several of them.
    static func copy(with more: [Storage] = []) -> ServerCopy {
        ServerCopy(machines: Dictionary(uniqueKeysWithValues: machines.map { ($0.id, $0) }), storages: StorageCopies(storages + more, holding: volumes))
    }

    // The host

    struct Host: Sendable {
        let threads: Int
        let memory: Int64
        let systemDisk: Usage
        let uptime: Duration
        /// What Proxmox itself takes, whatever its machines do.
        let ownThreads: Double
        let ownMemory: Int64
    }

    static let host = Host(
        threads: 12, memory: 16_537_034_752, systemDisk: Usage(used: 34_377_457_664, total: 72_722_055_168), uptime: .seconds(2_611_674),
        ownThreads: 0.0367 * 12 - 0.0468 * 2 - 0.0561 * 6, ownMemory: 12_632_784_896 - 26_501_120 - 1_298_239_488 - 8_955_846_250
    )

    static let details = NodeDetails(
        proxmoxVersion: "8.4.21", kernel: "6.8.12-4-pve",
        processor: .init(model: "Intel(R) Core(TM) i5-10500T CPU @ 2.30GHz", cores: 6, threads: 12),
        loadAverage: [0.12, 0.17, 0.19], swap: Usage(used: 441_974_784, total: 8_589_930_496)
    )

    static let bridges = [
        HostOffer.Bridge(name: "vmbr0", address: "192.168.1.125/24", comment: nil),
        HostOffer.Bridge(name: "vmbr1", address: nil, comment: "Labo réseau"),
    ]

    /// What the network had given to a card, by its hardware address.
    static let leases = ["BC:24:11:6D:21:59": "192.168.1.46"]

    // Storages

    private static let storages = [
        Storage(
            id: "aris/local", name: "local", node: node, isShared: false, usage: Usage(used: 34_377_461_760, total: 72_722_055_168),
            accepts: [.containerTemplate, .snippet, .backup, .installer]
        ),
        Storage(
            id: "aris/local-lvm", name: "local-lvm", node: node, isShared: false, usage: Usage(used: 46_614_402_459, total: 151_640_866_816),
            accepts: [.virtualMachineDisk, .containerDisk]
        ),
    ]

    private static let volumes = [
        // It came on the 30th.
        file("local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst", .containerTemplate, 129_954_319, 1_798_632_000),
        file("local:backup/vzdump-lxc-120-2026_11_05-23_01_39.tar.zst", .backup, 2_015_207_952, 1_793_916_099, machine: 120, notes: "labo-jenkins avant retrait 2026-11-05"),
        file("local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst", .backup, 17_331_114_004, 1_793_065_260, machine: 109),
        file("local:snippets/home-lab-110-user.yaml", .snippet, 2648, 1_788_982_919),
        file("local:iso/kali-linux.iso", .installer, 4_733_116_416, 1_773_697_580),
        file("local:vztmpl/ubuntu-24.04-standard_24.04-2_amd64.tar.zst", .containerTemplate, 141_589_318, 1_771_633_577),
        file("local:iso/ubuntu-22.04.5-live-server-amd64.iso", .installer, 2_136_926_208, 1_769_448_173),
        file("local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst", .containerTemplate, 123_731_847, 1_759_926_252),
        file("local:iso/debian-12.8.0-amd64-netinst.iso", .installer, 661_651_456, 1_735_835_157),
        disk("local-lvm:vm-100-disk-0", .containerDisk, 2_147_483_648, 1_793_948_366, machine: 100, holding: 691_326_976),
        disk("local-lvm:vm-109-disk-0", .containerDisk, 34_359_738_368, 1_790_895_443, machine: 109, holding: 8_239_415_296),
        disk("local-lvm:vm-110-disk-1", .virtualMachineDisk, 85_899_345_920, 1_788_983_076, machine: 110, holding: unmeasured * 20 / 21),
        disk("local-lvm:vm-110-cloudinit", .virtualMachineDisk, 4_194_304, 1_788_983_076, machine: 110, holding: 0),
        disk("local-lvm:vm-110-disk-0", .virtualMachineDisk, 4_194_304, 1_788_983_075, machine: 110, holding: 0),
        disk("local-lvm:vm-108-disk-0", .containerDisk, 4_294_967_296, 1_788_982_327, machine: 108, holding: unmeasured / 21),
    ]

    /// Written on `local-lvm`, and not in the containers that were on. It is on the disks of 108 and 110: nobody knows how much on each, so they share it by size.
    private static let unmeasured: Int64 = 46_614_402_459 - 691_326_976 - 8_239_415_296

    private static func file(_ id: String, _ kind: Volume.Kind, _ size: Int64, _ date: Double, machine: Machine.ID? = nil, notes: String? = nil) -> VolumeCopy {
        VolumeCopy(id: id, kind: kind, size: size, content: size, createdAt: Date(timeIntervalSince1970: date), machine: machine, notes: notes)
    }

    private static func disk(_ id: String, _ kind: Volume.Kind, _ size: Int64, _ date: Double, machine: Machine.ID, holding content: Int64) -> VolumeCopy {
        VolumeCopy(id: id, kind: kind, size: size, content: content, createdAt: Date(timeIntervalSince1970: date), machine: machine)
    }

    // Machines

    static let machines = [
        running(
            100, .container,
            [
                "arch": "amd64", "cores": "1", "description": "accueil.example.org\n", "features": "nesting=1", "hostname": "accueil-web", "memory": "256",
                "net0": "name=eth0,bridge=vmbr0,gw=192.168.1.1,hwaddr=BC:24:11:6D:65:81,ip=192.168.1.74/24,type=veth",
                "onboot": "1", "ostype": "debian", "rootfs": "local-lvm:vm-100-disk-0,size=2G", "swap": "128", "unprivileged": "1",
            ],
            .init(processor: 0, memory: 26_501_120, memoryOnHost: 26_501_120, disk: 691_326_976, uptime: .seconds(2_611_660), received: 7_842_961_358, sent: 2_619_595),
            fileSystem: 2_040_373_248
        ),
        MachineCopy(id: 108, kind: .container, configuration: Configuration([
            "arch": "amd64", "cores": "1", "description": "vitrine.example.org\n", "hostname": "vitrine-web", "memory": "512",
            "net0": "name=eth0,bridge=vmbr0,hwaddr=BC:24:11:3B:52:C1,ip=dhcp,type=veth",
            "onboot": "1", "ostype": "debian", "rootfs": "local-lvm:vm-108-disk-0,size=4G", "swap": "256", "unprivileged": "1",
        ])),
        running(
            109, .container,
            [
                "arch": "amd64", "cores": "2",
                "description": "Intranet de développement. Pas de route publique activée.\n",
                "features": "nesting=1,keyctl=1", "hostname": "labo-intranet-dev", "memory": "4096",
                "net0": "name=eth0,bridge=vmbr0,firewall=1,hwaddr=BC:24:11:6D:21:59,ip=dhcp,type=veth",
                "onboot": "1", "ostype": "debian", "parent": "pre-sso-1a2b3c4d", "rootfs": "local-lvm:vm-109-disk-0,size=32G", "swap": "512",
                "tags": "private-dev;labo-intranet", "unprivileged": "1",
            ],
            .init(processor: 0.0468, memory: 1_298_239_488, memoryOnHost: 1_298_239_488, disk: 8_239_415_296, uptime: .seconds(2_611_613), received: 8_820_374_338, sent: 261_494_165),
            fileSystem: 33_636_024_320,
            snapshot: Snapshot(
                id: "pre-sso-1a2b3c4d", takenAt: Date(timeIntervalSince1970: 1_793_071_807),
                notes: "Cold full-rootfs recovery point before the SSO release 1a2b3c4d; includes both databases", holdsMemory: false
            )
        ),
        running(
            110, .virtualMachine,
            [
                "agent": "enabled=1", "balloon": "0", "bios": "ovmf", "boot": "order=scsi0", "cicustom": "user=local:snippets/home-lab-110-user.yaml",
                "cores": "6", "cpu": "host", "description": "https://example.org/home-lab",
                "efidisk0": "local-lvm:vm-110-disk-0,efitype=4m,pre-enrolled-keys=1,size=4M", "ide2": "local-lvm:vm-110-cloudinit,media=cdrom",
                "ipconfig0": "ip=dhcp", "machine": "q35", "memory": "10240", "meta": "creation-qemu=9.0.2,ctime=1788983075", "name": "home-lab",
                "net0": "virtio=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1", "onboot": "1", "ostype": "l26",
                "scsi0": "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1", "scsihw": "virtio-scsi-single", "serial0": "socket",
                "smbios1": "uuid=5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f", "sockets": "1", "vga": "serial0", "vmgenid": "1d2c3b4a-5f6e-4d7c-8b9a-0f1e2d3c4b5a",
            ],
            .init(processor: 0.0561, memory: 8_955_846_250, memoryOnHost: 8_955_846_250, disk: nil, uptime: .seconds(2_611_612), received: 10_326_828_956, sent: 3_613_873_146)
        ),
    ]

    private static func running(
        _ id: Machine.ID, _ kind: Machine.Kind, _ options: [String: String], _ load: Machine.Load, fileSystem: Int64? = nil, snapshot: Snapshot? = nil
    ) -> MachineCopy {
        let configuration = Configuration(options)
        return MachineCopy(
            id: id, kind: kind, configuration: configuration, run: .init(configuration: configuration, figures: .measured(load, fileSystem: fileSystem)),
            // Nobody read how it was set up at the time: as it is now is the closest there is.
            snapshots: snapshot.map { [.init(snapshot: $0, configuration: configuration)] } ?? [], wasMeasured: true
        )
    }

    /// The hour before the recording, minute by minute.
    static func history(of machine: Machine.ID) throws(ProxmoxError) -> [UsageSample] {
        guard let file = Bundle.main.url(forResource: "recorded-hour", withExtension: "json"),
              let points = try? JSONDecoder().decode([String: [[Double]]].self, from: Data(contentsOf: file))
        else { throw .unexpectedResponse("recorded-hour.json") }
        let memory = machines.first { $0.id == machine }?.configuration[.memory] ?? 0
        return (points[String(machine)] ?? []).map { point in
            UsageSample(
                date: Date(timeIntervalSince1970: point[0]), processor: point[1], memory: Usage(used: Int64(point[2]), total: memory),
                received: point[3], sent: point[4], read: point[5], written: point[6]
            )
        }
    }
}

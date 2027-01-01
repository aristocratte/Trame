import ProxmoxKit

/// The disks of the copy: the one of the server, and two spare ones, to try the rest.
actor DisksCopy: HostDisksLink {
    private unowned let link: RecordedLink
    private var disks: [HostDisk]
    private var pools: [DiskPool]

    init(beside link: RecordedLink) {
        self.link = link
        disks = [
            HostDisk(path: "/dev/nvme0n1", model: "SSSTC CL1-8D256-HP", kind: .nvme, size: 256_060_514_304, health: .good, life: 0.99, use: nil, hasPartitionTable: true, partitions: [
                .init(path: "/dev/nvme0n1p1", size: 1_031_168, use: "BIOS boot", isMounted: false), .init(path: "/dev/nvme0n1p2", size: 1 << 30, use: "EFI", isMounted: true),
                .init(path: "/dev/nvme0n1p3", size: 254_985_707_008, use: "LVM", isMounted: false),
            ]),
            HostDisk(path: "/dev/sda", model: "Disque d’essai A", kind: .ssd, size: 1 << 40, health: .good, life: 0.87, use: nil, hasPartitionTable: false, partitions: []),
            HostDisk(path: "/dev/sdb", model: "Disque d’essai B", kind: .hdd, size: 4 << 40, health: .unknown, life: nil, use: nil, hasPartitionTable: false, partitions: [.init(path: "/dev/sdb1", size: 4 << 40, use: "ntfs", isMounted: false)]),
        ]
        pools = [
            DiskPool(name: "pve", kind: .lvm, usage: Usage(used: 237_800_259_584, total: 254_984_323_072), members: ["/dev/nvme0n1p3"]),
            DiskPool(name: "data", kind: .thin(group: "pve"), usage: Usage(used: 47_842_693_480, total: 151_640_866_816)),
        ]
    }

    func physicalDisks(of node: Node.ID) -> [HostDisk] { disks }
    func diskPools(of node: Node.ID) -> [DiskPool] { pools }

    func report(on disk: HostDisk.ID, of node: Node.ID) -> DiskReport {
        disk.contains("nvme")
            ? DiskReport(health: .good, facts: [.init(name: "Critical Warning", value: "0x00"), .init(name: "Temperature", value: "41 Celsius"), .init(name: "Available Spare", value: "100%"), .init(name: "Percentage Used", value: "1%"), .init(name: "Data Units Written", value: "9,870,412 [5.05 TB]"), .init(name: "Power On Hours", value: "6,214"), .init(name: "Unsafe Shutdowns", value: "37")])
            : DiskReport(health: .good, attributes: [.init(id: 5, name: "Reallocated_Sector_Ct", value: 100, threshold: 10, raw: "0"), .init(id: 9, name: "Power_On_Hours", value: 95, threshold: 0, raw: "21034"), .init(id: 194, name: "Temperature_Celsius", value: 66, threshold: 0, raw: "34"), .init(id: 241, name: "Total_LBAs_Written", value: 99, threshold: 0, raw: "48210338112")])
    }

    private func change(_ path: String, use: String?) {
        disks = disks.map { $0.path == path ? HostDisk(path: $0.path, model: $0.model, kind: $0.kind, size: $0.size, health: $0.health, life: $0.life, use: use, hasPartitionTable: use != nil, partitions: []) : $0 }
    }

    private func start(_ kind: String, about subject: String, _ finish: @escaping @Sendable (isolated DisksCopy) -> Void) async throws(ProxmoxError) -> TaskID {
        try await link.book.start(kind, about: subject, lasting: 3, writing: []) { [weak self] () async throws(ProxmoxError) in if let self { await finish(self) } }
    }

    func make(_ plan: DiskPlan, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        for path in plan.disks where disks.first(where: { $0.path == path })?.isFree != true { throw .rejected("device '\(path)' is already in use") }
        let kinds: [DiskPlan.Shape: DiskPool.Kind] = [.zfs: .zfs, .directory: .folder, .lvm: .lvm, .lvmthin: .thin(group: plan.name)]
        let size = disks.filter { plan.disks.contains($0.path) }.map(\.size).min() ?? 0
        let made = DiskPool(name: plan.shape == .directory ? "/mnt/pve/\(plan.name)" : plan.name, kind: kinds[plan.shape] ?? .zfs, usage: plan.shape == .directory ? nil : Usage(used: 0, total: size), members: plan.disks, state: plan.shape == .zfs ? "ONLINE" : nil)
        return try await start("\(plan.shape == .directory ? "dir" : plan.shape.rawValue)create", about: plan.name) { copy in
            for path in plan.disks { copy.change(path, use: plan.shape == .zfs ? "ZFS" : plan.shape == .directory ? plan.fileSystem.rawValue : "LVM") }
            copy.pools.append(made)
        }
    }

    func destroy(_ pool: DiskPool, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try await start("zfsremove", about: "") { copy in
            copy.pools.removeAll { $0 == pool }
            for path in pool.members { copy.change(path, use: nil) }
        }
    }

    func wipe(_ path: String, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        if path.contains("nvme0n1") { throw .rejected("disk/partition '\(path)' has a holder") }
        return try await start("wipedisk", about: "") { $0.change(path, use: nil) }
    }

    func prepare(_ disk: HostDisk.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID { try await start("diskinit", about: "") { $0.change(disk, use: nil) } }
}

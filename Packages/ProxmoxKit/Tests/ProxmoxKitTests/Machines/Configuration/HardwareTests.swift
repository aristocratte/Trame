import Testing
@testable import ProxmoxKit

/// Disks and network cards, as the real configurations write them, and in the odd forms Proxmox also takes.
struct HardwareTests {
    @Test func `the disks of a container`() {
        let disks = Configuration([
            "rootfs": "local-lvm:vm-109-disk-0,size=32G", "mp10": "nas:subvol-109-disk-1,mp=/srv,size=1.5T", "mp2": "/mnt/data,mp=/data",
            "unused0": "local-lvm:vm-109-disk-7",
        ]).disks
        #expect(disks == [
            Disk(id: "rootfs", volume: "local-lvm:vm-109-disk-0", size: 34_359_738_368, use: .data),
            Disk(id: "mp2", volume: "/mnt/data", size: nil, use: .folder("/data")),
            Disk(id: "mp10", volume: "nas:subvol-109-disk-1", size: 1_649_267_441_664, use: .folder("/srv")),
            Disk(id: "unused0", volume: "local-lvm:vm-109-disk-7", size: nil, use: .unused),
        ])
        #expect(disks.map(\.canGrow) == [true, false, true, false])
        #expect(disks.map(\.storage) == ["local-lvm", nil, "nas", "local-lvm"])
    }

    @Test func `the disks of a virtual machine`() {
        let disks = Configuration([
            "scsi0": "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1", "ide2": "local-lvm:vm-110-cloudinit,media=cdrom", "ide0": "none,media=cdrom",
            "sata1": "file=local:iso/debian.iso,media=cdrom,size=631M", "efidisk0": "local-lvm:vm-110-disk-0,efitype=4m,pre-enrolled-keys=1,size=4M",
            "scsihw": "virtio-scsi-single", "virtiofs0": "photos",
        ]).disks
        #expect(disks == [
            Disk(id: "scsi0", volume: "local-lvm:vm-110-disk-1", size: 85_899_345_920, use: .data),
            Disk(id: "sata1", volume: "local:iso/debian.iso", size: 661_651_456, use: .media),
            Disk(id: "ide0", volume: "none", size: nil, use: .media),
            Disk(id: "ide2", volume: "local-lvm:vm-110-cloudinit", size: nil, use: .media),
            Disk(id: "efidisk0", volume: "local-lvm:vm-110-disk-0", size: 4_194_304, use: .firmware),
        ])
        #expect(disks.map(\.isCloudInit) == [false, false, false, true, false])
        #expect(disks.map(\.canGrow) == [true, false, false, false, false])
    }

    @Test func `disks asked for and not made yet`() {
        let asked = Configuration(["scsi1": "local-lvm:32,ssd=1", "mp0": "nas:0.5,mp=/srv", "ide2": "local-lvm:cloudinit", "tpmstate0": "local-lvm:1,version=v2.0"])
        #expect(asked.disks.allSatisfy { $0.isPlanned && !$0.canGrow })
        #expect(asked.disk("scsi1")?.size == 34_359_738_368)
        #expect(asked.disk("mp0")?.size == 536_870_912)
        #expect(asked.disk("ide2")?.use == .media)
        // Proxmox makes it as large as a TPM needs, whatever is asked.
        #expect(asked.disk("tpmstate0")?.size == nil)
        #expect(Configuration(["scsi1": "local-lvm:99999999999999999999"]).disk("scsi1")?.size == nil)
        #expect(Configuration(["scsi0": "local-lvm:vm-110-disk-1,size=80G"]).disks.first?.isPlanned == false)
    }

    @Test func `an unused disk that is plugged in again is listed once`() {
        #expect(Configuration(["unused0": "local-lvm:vm-110-disk-2", "scsi1": "local-lvm:vm-110-disk-2,ssd=1"]).disks.map(\.id) == ["scsi1"])
    }

    @Test func `what is no disk is not taken for one`() {
        let configuration = Configuration(["cores": "4", "net0": "virtio", "scsihw": "lsi", "scsi0": ""])
        for slot in ["cores", "net0", "scsihw", "scsi0", "scsi1"] { #expect(configuration.disk(slot) == nil) }
        #expect(configuration.disks.isEmpty)
    }

    @Test func `the cards of a container`() {
        let cards = Configuration([
            "net0": "name=eth0,bridge=vmbr0,firewall=1,hwaddr=BC:24:11:6D:21:59,ip=dhcp,tag=20,type=veth",
            "net1": "name=eth1,bridge=vmbr1,hwaddr=BC:24:11:6D:21:60,ip=manual,link_down=1,type=veth",
        ]).networkCards(in: .container)
        #expect(cards == [
            NetworkCard(id: "net0", name: "eth0", hardwareAddress: "BC:24:11:6D:21:59", bridge: "vmbr0", vlan: 20, hasFirewall: true, assignedAddress: "dhcp"),
            NetworkCard(
                id: "net1", name: "eth1", hardwareAddress: "BC:24:11:6D:21:60", bridge: "vmbr1", vlan: nil, hasFirewall: false, isUnplugged: true, assignedAddress: nil
            ),
        ])
    }

    @Test(arguments: [
        ("e1000=BC:24:11:4A:7E:BB,bridge=vmbr0", "e1000", "BC:24:11:4A:7E:BB"), ("model=vmxnet3,macaddr=BC:24:11:4A:7E:BB,bridge=vmbr0", "vmxnet3", "BC:24:11:4A:7E:BB"),
        ("virtio,bridge=vmbr0", "virtio", nil), ("bridge=vmbr0,igb=BC:24:11:4A:7E:BB", "igb", "BC:24:11:4A:7E:BB"),
    ])
    func `a virtual machine's card names its model in several ways`(text: String, model: String, address: String?) throws {
        let card = try #require(Configuration(["net0": text, "ipconfig0": "ip=192.168.1.50/24,gw=192.168.1.1"]).networkCards(in: .virtualMachine).first)
        #expect((card.name, card.hardwareAddress, card.bridge) == (model, address, "vmbr0"))
        #expect(card.assignedAddress == "192.168.1.50/24")
    }

    @Test func `another model keeps the address, and another address keeps the model`() {
        var configuration = Configuration(["net0": "virtio=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1"])
        configuration[.cardModel(of: "net0")] = "e1000"
        #expect(configuration["net0"] == "e1000=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1")
        // Typed key after key.
        for typed in ["BC:24:11:4A:7E:B", "", "B", "BC:24:11:00:00:01"] { configuration[.hardwareAddress(of: "net0", in: .virtualMachine)] = typed }
        #expect(configuration["net0"] == "e1000=BC:24:11:00:00:01,bridge=vmbr0,firewall=1")
        configuration[.hardwareAddress(of: "net0", in: .virtualMachine)] = ""
        #expect(configuration["net0"] == "e1000,bridge=vmbr0,firewall=1")
    }

    @Test func `a new card, whichever way it is put together`() {
        var configuration = Configuration()
        configuration[.bridge(of: "net1")] = "vmbr0"
        configuration[.cardModel(of: "net1")] = "virtio"
        configuration[.vlan(of: "net1")] = 20
        #expect(configuration["net1"] == "virtio,bridge=vmbr0,tag=20")
        #expect(configuration.freeSlot(of: "net", below: 32) == "net0")
    }
}

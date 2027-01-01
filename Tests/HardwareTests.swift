import ProxmoxKit
import Testing
@testable import Trame

struct DriveTests {
    @Test(arguments: [
        (["ostype": "l26", "virtio0": "local-lvm:vm-1-disk-0", "virtio1": "local-lvm:vm-1-disk-1", "scsi0": "local-lvm:vm-1-disk-2"], "virtio2"),
        (["ostype": "l26"], "scsi0"),
        // Windows has no driver for the first two.
        (["ostype": "win11"], "sata0"),
        // A drive for discs says nothing of where the disks are.
        (["ostype": "l26", "sata0": "none,media=cdrom"], "scsi0"),
        (["ide0": "a:x", "ide1": "a:y", "ide2": "a:z", "ide3": "a:t"], "sata0"),
    ])
    func `a new disk goes next to the others, or where the system needs no driver`(options: [String: String], slot: String) {
        #expect(DriveSlots(taken: Configuration(options)).forDisk == slot)
    }

    @Test func `a disc goes where Proxmox puts it, then anywhere but on VirtIO`() {
        var taken = Configuration()
        #expect(DriveSlots(taken: taken).forDisc == "ide2")
        taken["ide2"] = "none,media=cdrom"
        #expect(DriveSlots(taken: taken).forDisc == "ide0")
        for slot in ["ide0", "ide1", "ide3"] { taken[slot] = "none,media=cdrom" }
        #expect(DriveSlots(taken: taken).forDisc == "sata0")
    }

    @Test func `the volume of a container takes the first number that is free`() {
        let taken = Configuration(["rootfs": "a:vm-1-disk-0", "mp0": "a:vm-1-disk-1,mp=/a", "mp2": "a:vm-1-disk-2,mp=/b"])
        #expect(DriveSlots(taken: taken).forVolume == "mp1")
    }

    @Test func `a disk handed over to a container stays unplugged when nobody knows its folder`() {
        let slots = DriveSlots(taken: Configuration(["rootfs": "a:vm-1-disk-0"]))
        #expect(slots.slot(for: Disk(id: "mp3", volume: "a:x", size: 1, use: .folder("/srv")), in: .container) == "mp0")
        #expect(slots.slot(for: Disk(id: "unused2", volume: "a:x", size: nil, use: .unused), in: .container) == "unused0")
    }

    @Test func `a slot is not free before its disk has gone`() {
        let plugged = Configuration(["ostype": "l26", "scsi0": "a:vm-1-disk-0", "scsi1": "a:vm-1-disk-1"])
        var wanted = plugged
        wanted["scsi1"] = nil
        let inventory = Inventory(running: plugged, stored: plugged, wanted: wanted)
        #expect(DriveSlots(taken: inventory.everything).forDisk == "scsi2")
    }

    @Test func `a disk that is asked for says where and how large`() {
        #expect(DiskRequest(volume: "local-lvm:32") == DiskRequest(storage: "local-lvm", size: 32))
        #expect(DiskRequest(storage: "nas", size: 8).volume == "nas:8")
        for volume in ["local-lvm:vm-110-disk-1", "local-lvm:cloudinit", "none", "cdrom", "/mnt/media"] { #expect(DiskRequest(volume: volume) == nil) }
    }

    @Test func `another bus takes a disk without what it cannot do`() {
        var disk = PartDraft(slot: "scsi1", text: "a:32,discard=on,ssd=1,iothread=1,ro=1,vendor=ACME,wwn=0x5000c50015ea71aa,cache=writeback")
        disk.plug(into: "virtio0")
        #expect(disk.slot == "virtio0")
        #expect(disk.text == "a:32,discard=on,iothread=1,ro=1,cache=writeback")
        disk.plug(into: "sata2")
        #expect(disk.text == "a:32,discard=on,cache=writeback")
    }

    @Test func `a setting put back is no change, even when the server had written the usual value`() {
        let found = Configuration(["scsi0": "a:vm-1-disk-0,backup=1,size=32G"])
        var disk = PartDraft(slot: "scsi0", in: found)
        disk[.isBackedUp("scsi0")] = false
        #expect(disk.text == "a:vm-1-disk-0,backup=0,size=32G")
        disk[.isBackedUp("scsi0")] = true
        #expect(disk.text == found["scsi0"])
    }

    /// Being asked to forget `unused0`, Proxmox destroys what is in it.
    @Test func `plugging a disk back never asks to forget it`() {
        let stored = Configuration(["scsi0": "a:vm-1-disk-0", "unused0": "a:vm-1-disk-1"])
        var wanted = stored
        wanted.plug(PartDraft(slot: "scsi1", text: "a:vm-1-disk-1"))
        let change = ConfigurationChange(from: stored, to: wanted)
        #expect(change.values == ["scsi1": "a:vm-1-disk-1"])
        #expect(change.removals.isEmpty)
        #expect(Inventory(running: stored, stored: stored, wanted: wanted).everything.disks.map(\.id) == ["scsi0", "scsi1"])
    }

    @Test func `the disk a machine starts from leads, and the others keep their order`() {
        let configuration = Configuration(["boot": "order=scsi1", "virtio0": "a:x", "scsi0": "a:y", "scsi1": "a:z", "unused0": "a:t"])
        let inventory = Inventory(running: configuration, stored: configuration, wanted: configuration)
        #expect(inventory.disks.map(\.id) == ["scsi1", "virtio0", "scsi0", "unused0"])
    }

    @Test func `a disc does not keep the size of the one before`() {
        let drive = PartDraft(slot: "ide2", text: "local:iso/debian.iso,media=cdrom,size=631M")
        #expect(drive.holding("local:iso/kali.iso").text == "local:iso/kali.iso,media=cdrom")
        #expect(drive.holding("none").text == "none,media=cdrom")
        #expect(drive.holding("local:iso/debian.iso") == drive)
    }

    @Test func `parts show where they stand`() {
        let running = Configuration(["scsi0": "a", "scsi1": "b", "net0": "c"])
        let stored = Configuration(["scsi0": "a", "scsi1": "b", "net1": "d"])
        let wanted = Configuration(["scsi0": "a", "net1": "d", "scsi2": "e"])
        let inventory = Inventory(running: running, stored: stored, wanted: wanted)
        #expect(inventory.presence(of: "scsi0") == .settled)
        #expect(inventory.presence(of: "scsi2") == .planned)
        #expect(inventory.presence(of: "scsi1") == .leaving)
        // Taken away on the server, and still plugged into the machine that runs.
        #expect(inventory.presence(of: "net0") == .leavingAtRestart)
        // The other way round: on the server, and not yet in the machine.
        #expect(inventory.presence(of: "net1") == .settled)
        #expect(Set(inventory.everything.options.keys) == ["scsi0", "scsi1", "scsi2", "net0", "net1"])
    }
}

struct SizeScaleTests {
    /// 80 GiB on a storage that has 100 left, in a bar of 360 points: two points for each.
    private let scale = SizeScale(current: 80, free: 100)

    @Test func `a disk can only grow, up to what its storage has left`() {
        #expect(scale.smallest == 81)
        #expect(scale.largest == 180)
        #expect(scale.size(at: 0, over: 360) == 81)
        #expect(scale.size(at: 240, over: 360) == 120)
        #expect(scale.size(at: 9999, over: 360) == 180)
        #expect(scale.share(of: 80) == 80.0 / 180)
        // Typed, not dragged: a storage may promise more than it has.
        #expect(scale.share(of: 500) == 1)
        #expect(scale.remainder(after: 100) == 80)
        #expect(scale.remainder(after: 200) == -20)
    }

    @Test func `a full storage still leaves one step to grow`() {
        let full = SizeScale(current: 2, free: 0)
        #expect(full.smallest == 3)
        #expect(full.largest == 3)
        #expect(full.suggestion == 3)
    }

    @Test(arguments: [(2.0, 3), (4, 5), (32, 40), (80, 100), (500, 600), (2.5, 3)])
    func `about a quarter more is offered, in a round figure`(current: Double, suggestion: Int) {
        #expect(SizeScale(current: current, free: 10_000).suggestion == suggestion)
    }

    @Test func `a large storage is dragged in larger steps`() {
        let large = SizeScale(current: 0, free: 10_000)
        #expect(large.step(over: 500) == 20)
        #expect(large.size(at: 251, over: 500).isMultiple(of: 20))
        #expect(scale.step(over: 360) == 1)
    }
}

struct DiskCommandTests {
    private let disk = Disk(id: "scsi1", volume: "a:vm-1-disk-1", size: 1 << 30, use: .data)
    private let unplugged = Disk(id: "unused0", volume: "a:vm-1-disk-2", size: nil, use: .unused)

    private func situation(
        _ kind: Machine.Kind = .virtualMachine, isOn: Bool = false, isBusy: Bool = false, isProtected: Bool = false, change: DiskSituation.Change? = nil,
        hasOtherStorage: Bool = true, hasOtherMachine: Bool = true
    ) -> DiskSituation {
        DiskSituation(kind: kind, isOn: isOn, isBusy: isBusy, isProtected: isProtected, change: change, hasOtherStorage: hasOtherStorage, hasOtherMachine: hasOtherMachine)
    }

    @Test func `nothing stands in the way of a machine that is off`() {
        for command in [DiskCommand.grow, .move, .give, .unplug] { #expect(situation().obstacle(to: command, on: disk) == nil) }
    }

    @Test func `a disk in use is not handed over, one that is unplugged is`() {
        #expect(situation(isOn: true).obstacle(to: .give, on: disk) == "Quand la machine est éteinte")
        #expect(situation(isOn: true).obstacle(to: .give, on: unplugged) == nil)
    }

    @Test func `a container has to be off to move its volumes, a virtual machine does not`() {
        #expect(situation(.container, isOn: true).obstacle(to: .move, on: disk) != nil)
        #expect(situation(isOn: true).obstacle(to: .move, on: disk) == nil)
        #expect(situation(isOn: true).obstacle(to: .move, on: Disk(id: "tpmstate0", volume: "a:x", size: 1, use: .trustedModule)) != nil)
    }

    /// Applying afterwards would plug the volume it had before back in.
    @Test func `a job waits for the changes of its disk`() {
        for command in [DiskCommand.grow, .move, .give] {
            #expect(situation(change: .unapplied).obstacle(to: command, on: disk) == "Appliquez d’abord les modifications")
            #expect(situation(change: .waitingForRestart).obstacle(to: command, on: disk) == "Redémarrez d’abord la machine")
        }
        #expect(situation(change: .unapplied).obstacle(to: .unplug, on: disk) == nil)
    }

    @Test func `a protected machine keeps its disks`() {
        #expect(situation(isProtected: true).obstacle(to: .unplug, on: disk) != nil)
        #expect(situation(isProtected: true).obstacle(to: .destroy, on: unplugged) != nil)
        #expect(situation(isProtected: true).obstacle(to: .grow, on: disk) == nil)
    }

    @Test func `only commands that mean something are offered`() {
        func offered(_ disk: Disk) -> [DiskCommand] { DiskCommand.allCases.filter { DiskSituation.isOffered($0, for: disk) } }
        #expect(offered(disk) == [.grow, .move, .give, .unplug])
        #expect(offered(unplugged) == [.move, .give, .destroy])
        #expect(offered(Disk(id: "rootfs", volume: "a:x", size: 1, use: .data)) == [.grow, .move])
        #expect(offered(Disk(id: "efidisk0", volume: "a:x", size: 1, use: .firmware)) == [.move, .unplug])
        #expect(offered(Disk(id: "ide2", volume: "local:iso/a.iso", size: 1, use: .media)) == [.unplug])
        #expect(offered(Disk(id: "mp0", volume: "/mnt/media", size: nil, use: .folder("/srv"))) == [.unplug])
    }
}

struct TypingCheckTests {
    private enum Verdict { case empty, unfinished, wrong, valid }

    private static func verdict(_ check: TypingCheck) -> Verdict {
        switch check {
        case .empty: .empty
        case .unfinished: .unfinished
        case .wrong: .wrong
        case .valid: .valid
        }
    }

    @Test(arguments: ["", "192", "192.168.", "192.168.1.74", "192.168.1.74/", "192.168.1.74/2", "192.168.1.74/24", "10.0.0.1/31"])
    func `an address is right from its first figure to its last`(text: String) {
        let expected: Verdict = text.isEmpty ? .empty : ["192.168.1.74/24", "10.0.0.1/31"].contains(text) ? .valid : .unfinished
        #expect(Self.verdict(IPVersion.four.check(address: text)) == expected)
    }

    @Test(arguments: [
        "192.168.1.300", "192..1", "1.2.3.4.5", "192.168.01.1", "abc", "192.168.1.74/33", "192.168.1.74/4", "192.168.1.74/x", "192.168/24",
        // The network itself, and everybody on it.
        "192.168.1.0/24", "192.168.1.255/24",
    ])
    func `typing more will not make these addresses right`(text: String) {
        #expect(Self.verdict(IPVersion.four.check(address: text)) == .wrong)
    }

    @Test func `an address of six is checked the same way`() {
        #expect(IPVersion.six.check(address: "2001:db8::5/64") == .valid)
        #expect(IPVersion.six.check(host: "fe80::1") == .valid)
        for text in ["2001", "2001:db8:", "2001:db8::5", "2001:db8::5/", "2001:db8::5/6"] { #expect(Self.verdict(IPVersion.six.check(address: text)) == .unfinished) }
        for text in ["2001:db8::5::1", "20011:db8::1", "g::1", "1:2:3:4:5:6:7:8:9", "::1/129"] { #expect(Self.verdict(IPVersion.six.check(address: text)) == .wrong) }
    }

    @Test func `a gateway is an address alone`() {
        #expect(IPVersion.four.check(host: "192.168.1.1") == .valid)
        #expect(Self.verdict(IPVersion.four.check(host: "192.168.1.1/24")) == .wrong)
    }

    @Test func `a network knows its own`() throws {
        let network = try #require(IPv4Network("192.168.1.74/24"))
        #expect(network.host == 74)
        #expect(network.last == 255)
        #expect(network.contains("192.168.1.1"))
        #expect(!network.contains("192.168.2.1"))
        #expect(IPv4Network("192.168.1.74") == nil)
        #expect(IPv4Network("192.168.1.74/40") == nil)
    }

    @Test(arguments: ["BC:24:11:6D:21:59", "bc-24-11-6d-21-59", "bc24116d2159", "bc24.116d.2159"])
    func `a hardware address is taken however it is typed`(text: String) {
        #expect(HardwareAddress.check(text) == .valid)
        #expect(HardwareAddress.tidy(text) == "BC:24:11:6D:21:59")
    }

    @Test func `a hardware address that cannot be one card's is refused`() {
        #expect(HardwareAddress.check("") == .empty)
        #expect(Self.verdict(HardwareAddress.check("BC:24")) == .unfinished)
        for text in ["BC:24:11:6D:21:5G", "BC:24:11:6D:21:59:00", "BD:24:11:6D:21:59"] { #expect(Self.verdict(HardwareAddress.check(text)) == .wrong) }
        // Not touched before it is complete.
        #expect(HardwareAddress.tidy("bc:24") == "bc:24")
    }

    @Test func `VLANs are numbers, and ranges for a virtual machine`() {
        #expect(VLANList.check("10, 20 100-110", in: .virtualMachine) == .valid)
        #expect(VLANList.tidy("10, 20 100-110") == "10;20;100-110")
        #expect(VLANList.check("10;20", in: .container) == .valid)
        #expect(Self.verdict(VLANList.check("10-20", in: .container)) == .wrong)
        #expect(Self.verdict(VLANList.check("10-", in: .virtualMachine)) == .unfinished)
        for text in ["0", "4095", "20-10", "10-20-30", "dix"] { #expect(Self.verdict(VLANList.check(text, in: .virtualMachine)) == .wrong) }
    }

    @Test func `two cards of a container cannot share a name`() {
        #expect(TypingCheck.cardName("eth1", besides: ["eth0"]) == .valid)
        #expect(Self.verdict(.cardName("eth0", besides: ["eth0"])) == .wrong)
        #expect(Self.verdict(.cardName("un-nom-trop-long", besides: [])) == .wrong)
        // Not acceptable: a card has to have one.
        #expect(!TypingCheck.cardName("", besides: []).isAcceptable)
    }

    @Test func `devices go by their identifier, their port or their address`() {
        for text in ["046d:c52b", "0x046d:0xc52b", "1-1.2", "3-4"] { #expect(TypingCheck.usbIdentifier(text) == .valid) }
        for text in ["046d", "046d:", "1-"] { #expect(Self.verdict(.usbIdentifier(text)) == .unfinished) }
        for text in ["clé", "046d:c52b:1"] { #expect(Self.verdict(.usbIdentifier(text)) == .wrong) }
        for text in ["0000:01:00.0", "0000:01:00", "01:00.1", "0000:01:00.0;0000:01:00.1"] { #expect(TypingCheck.pciIdentifier(text) == .valid) }
        #expect(Self.verdict(.pciIdentifier("0000:01")) == .unfinished)
        #expect(Self.verdict(.pciIdentifier("carte")) == .wrong)
        #expect(TypingCheck.mappingName("zigbee-1") == .valid)
        #expect(Self.verdict(.mappingName("1zigbee")) == .wrong)
    }

    @Test func `who owns the files is a list of ranges, or everybody as they are`() {
        #expect(TypingCheck.ownerMap("u:1000:100000:1 g:100:100100:50") == .valid)
        #expect(TypingCheck.ownerMap("passthrough") == .valid)
        #expect(Self.verdict(.ownerMap("u:1000:")) == .unfinished)
        #expect(Self.verdict(.ownerMap("x:1:2:3")) == .wrong)
        #expect(TypingCheck.owners(in: "u:1:2:3; g:4:5:6") == ["u:1:2:3", "g:4:5:6"])
    }
}

struct AddressingTests {
    private static let slot = "net0"

    @Test(arguments: [
        ("ip=dhcp", Addressing.Mode.dhcp), ("ip=192.168.1.74/24,gw=192.168.1.1", .fixed), ("ip=manual", .none), ("bridge=vmbr0", .none),
    ])
    func `what is written comes back as it was`(fields: String, mode: Addressing.Mode) {
        var card = PartDraft(slot: Self.slot, text: "name=eth0,\(fields)")
        let addressing = Addressing(.four, of: card)
        #expect(addressing.mode == mode)
        addressing.write(in: &card)
        #expect(card.text == "name=eth0,\(fields)")
    }

    @Test func `a gateway leaves with the fixed address, and both come back while choosing`() {
        var card = PartDraft(slot: Self.slot, text: "name=eth0,ip=192.168.1.74/24,gw=192.168.1.1")
        var addressing = Addressing(.four, of: card)
        addressing.mode = .dhcp
        addressing.write(in: &card)
        #expect(card.text == "name=eth0,ip=dhcp")
        addressing.mode = .fixed
        addressing.write(in: &card)
        #expect(card[.address(of: Self.slot, in: .container)] == "192.168.1.74/24")
        #expect(card[.gateway(of: Self.slot, in: .container)] == "192.168.1.1")
    }

    @Test func `the two versions do not meet`() {
        var card = PartDraft(slot: Self.slot, text: "name=eth0,ip=dhcp,ip6=auto")
        var six = Addressing(.six, of: card)
        #expect(six.mode == .automatic)
        (six.mode, six.address, six.gateway) = (.fixed, "2001:db8::5/64", "fe80::1")
        six.write(in: &card)
        #expect(card.text == "name=eth0,ip=dhcp,ip6=2001:db8::5/64,gw6=fe80::1")
    }

    @Test func `a fixed address has to be complete, its gateway may be missing`() {
        var addressing = Addressing(.four, of: PartDraft(slot: Self.slot, text: "ip=192.168.1.74/24"))
        #expect(addressing.isAcceptable)
        addressing.address = "192.168.1.74"
        #expect(!addressing.isAcceptable)
        addressing.mode = .dhcp
        #expect(addressing.isAcceptable)
    }

    @Test func `a gateway elsewhere is pointed out`() {
        var addressing = Addressing(.four, of: PartDraft(slot: Self.slot, text: "ip=192.168.1.74/24,gw=192.168.1.1"))
        #expect(!addressing.hasDistantGateway)
        addressing.gateway = "10.0.0.1"
        #expect(addressing.hasDistantGateway)
        // Nothing to say before both are typed.
        addressing.gateway = "10.0."
        #expect(!addressing.hasDistantGateway)
    }
}

struct AccessModeTests {
    @Test func `rights are read and written as Proxmox does`() throws {
        let mode = try #require(AccessMode("0640"))
        #expect([mode.owner, mode.group, mode.others] == [6, 4, 0])
        #expect(mode.text == "0640")
        #expect(AccessMode.usual.text == "0660")
        #expect([0, 2, 4, 6, 7].map(AccessMode.title) == ["Aucun droit", "Écrire", "Lire", "Lire et écrire", "Lire et écrire"])
        for text in ["", "660", "1660", "0690", "06600"] { #expect(AccessMode(text) == nil) }
    }
}

struct PartWordsTests {
    /// The virtual machine 110 of the recorded server, with more in it.
    private let configuration = Configuration([
        "boot": "order=scsi0", "vga": "serial0", "serial0": "socket",
        "scsi0": "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1", "scsi1": "local-lvm:vm-110-disk-2,cache=writeback,backup=0,mbps_rd=200,size=250G",
        "ide2": "local-lvm:vm-110-cloudinit,media=cdrom", "ide0": "none,media=cdrom", "sata0": "local:iso/debian-12.8.0.iso,media=cdrom,size=631M",
        "efidisk0": "local-lvm:1,efitype=4m,pre-enrolled-keys=1", "tpmstate0": "local-lvm:vm-110-disk-4,size=4M,version=v2.0", "unused0": "local-lvm:vm-110-disk-3",
        "net0": "virtio=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1", "net1": "e1000=BC:24:11:00:AA:10,bridge=vmbr1,tag=20,rate=12.5,link_down=1", "ipconfig0": "ip=dhcp",
        "usb0": "046d:c52b,usb3=1", "usb1": "spice", "hostpci0": "0000:01:00,pcie=1", "rng0": "/dev/urandom,max_bytes=1024", "watchdog": "i6300esb,action=reset",
    ])

    private func drive(_ slot: String) throws -> DriveIdentity {
        DriveIdentity(try #require(configuration.disk(slot)), in: configuration)
    }

    @Test func `a disk says what it is, where it is, and what is unusual about it`() throws {
        #expect(try drive("scsi0").title == "Disque de démarrage")
        #expect(try drive("scsi0").facts == ["scsi0", "local-lvm:vm-110-disk-1", "TRIM, SSD"])
        #expect(try drive("scsi1").title == "Disque de données")
        #expect(try drive("scsi1").facts.last == "Hors sauvegardes, Cache writeback, Débit limité")
        #expect(try drive("unused0").title == "Disque débranché")
        #expect(try drive("tpmstate0").title == "Module TPM 2.0")
    }

    @Test func `a drive says what is in it`() throws {
        #expect(try drive("ide2").title == "Disque cloud-init")
        #expect(try drive("ide0").facts == ["ide0", "Vide"])
        #expect(try drive("sata0").facts == ["sata0", "debian-12.8.0.iso"])
        #expect(Disk(id: "ide0", volume: "none", size: 661_651_456, use: .media).shownSize == nil)
    }

    /// Asked for with the size `1`, they are made of 4 MiB.
    @Test func `the disk of a firmware does not show the size it was asked with`() throws {
        #expect(try drive("efidisk0").facts.contains("À créer sur local-lvm"))
        #expect(try #require(configuration.disk("efidisk0")).shownSize == 4 << 20)
    }

    @Test func `the volumes of a container go by their folder`() throws {
        let container = Configuration([
            "rootfs": "local-lvm:vm-109-disk-0,size=32G", "mp0": "local-lvm:vm-109-disk-1,mp=/srv/data,size=8G", "mp1": "/mnt/media,mp=/media,ro=1,mountoptions=noatime;nodev",
        ])
        let words = container.disks.map { DriveIdentity($0, in: container) }
        #expect(words.map(\.title) == ["Disque système", "/srv/data", "/media"])
        // Proxmox leaves a volume out of the backups unless told otherwise. A folder of the server is never in them.
        #expect(words[1].facts == ["mp0", "local-lvm:vm-109-disk-1", "Hors sauvegardes"])
        #expect(words[2].facts == ["mp1", "/mnt/media", "Lecture seule, noatime, nodev"])
    }

    @Test func `a card says its address, asked for or found`() throws {
        let cards = configuration.networkCards(in: .virtualMachine)
        let first = CardIdentity(try #require(cards.first), of: .virtualMachine, in: configuration, found: ["192.168.1.46"])
        #expect(first.title == "Carte VirtIO")
        #expect(first.address == .init(main: "192.168.1.46", note: "DHCP"))
        let second = CardIdentity(try #require(cards.last), of: .virtualMachine, in: configuration, found: [])
        #expect(second.facts == ["net1", "vmbr1", "Câble débranché", "VLAN 20", "12,5\u{00A0}Mo/s au plus"])
        #expect(second.address == nil)
    }

    @Test(arguments: [
        ("ip=dhcp", CardIdentity.Address(main: "DHCP")), ("ip=192.168.1.74/24,gw=192.168.1.1", .init(main: "192.168.1.74/24", note: "Passerelle 192.168.1.1")),
        ("ip=192.168.1.74/24", .init(main: "192.168.1.74/24", note: "Fixe")), ("ip=10.0.0.5/24,ip6=auto", .init(main: "10.0.0.5/24", note: "IPv6 par SLAAC")),
        ("ip6=dhcp", .init(main: "IPv6 par DHCP")),
    ])
    func `an address is said with where it comes from`(fields: String, address: CardIdentity.Address) throws {
        let container = Configuration(["net0": "name=eth0,bridge=vmbr0,\(fields)"])
        let card = try #require(container.networkCards(in: .container).first)
        #expect(CardIdentity(card, of: .container, in: container, found: []).address == address)
    }

    @Test func `a device goes by the name the server gives it`() throws {
        let server = HostOffer(
            bridges: [], processorModels: [], chipsets: [], pciDevices: [.init(id: "0000:01:00.0", name: "Quadro P400")],
            usbDevices: [.init(id: "046d:c52b", name: "Unifying Receiver")], sharedFolders: []
        )
        func words(_ slot: String) throws -> DeviceIdentity {
            DeviceIdentity(try #require(configuration.devices(in: .virtualMachine).first { $0.id == slot }), in: configuration, on: server)
        }
        #expect(try words("usb0").title == "Unifying Receiver")
        #expect(try words("usb0").facts == ["usb0", "046d:c52b", "USB 3"])
        #expect(try words("usb1").title == "USB par SPICE")
        #expect(try words("hostpci0").title == "Quadro P400")
        #expect(try words("hostpci0").facts == ["hostpci0", "0000:01:00", "Toutes ses fonctions", "PCI Express"])
        #expect(try words("serial0").facts.last == "Sert d’écran")
        #expect(try words("rng0").facts.last == "1\u{00A0}Ko toutes les 1\u{202F}000\u{00A0}ms")
        #expect(try words("watchdog").facts == ["watchdog", "i6300esb", "Redémarrer"])
    }

    @Test func `a machine is only offered what it does not have yet`() {
        #expect(DeviceKind.watchdog.freeSlot(in: configuration) == nil)
        #expect(DeviceKind.randomSource.freeSlot(in: configuration) == nil)
        #expect(DeviceKind.soundCard.freeSlot(in: configuration) == "audio0")
        #expect(DeviceKind.usb.freeSlot(in: configuration) == "usb2")
        #expect(DeviceKind.offered(to: .container) == [.node])
    }

    @Test func `a device given another way forgets the first`() {
        var device = PartDraft(slot: "usb0", text: "046d:c52b,usb3=1")
        var source = DeviceSource(of: device)
        (source.mode, source.mapping) = (.mapping, "zigbee")
        source.write(in: &device)
        #expect(DeviceSource(of: device).mode == .mapping)
        #expect(device[.usbDevice(of: "usb0")].isEmpty)
        #expect(device[.isUSB3("usb0")])
        source.mode = .spice
        source.write(in: &device)
        #expect(device.text == "spice,usb3=1")
    }
}

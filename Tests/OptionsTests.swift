import CryptoKit
import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct VirtualDisplayTests {
    @Test(arguments: ["std", "virtio", "virtio-gl", "qxl", "qxl2", "qxl3", "qxl4", "vmware", "cirrus", "serial0", "serial3", "none"])
    func `every display is written back as it was read`(text: String) {
        #expect(VirtualDisplay(text)?.text == text)
    }

    @Test func `one nobody knows is not taken for another`() {
        #expect(VirtualDisplay("qxl5") == nil)
        #expect(VirtualDisplay("virtio-next") == nil)
    }

    @Test func `a card stays the same whatever its screens or its port`() {
        #expect(VirtualDisplay.spice(screens: 1).isSameCard(as: .spice(screens: 4)))
        #expect(VirtualDisplay.serial(port: 0).isSameCard(as: .serial(port: 2)))
        #expect(!VirtualDisplay.virtio.isSameCard(as: .virgl))
    }
}

struct ChipsetTests {
    @Test(arguments: ["", "q35", "pc-q35-9.0", "pc-i440fx-9.2+pve1"])
    func `a chipset is written back as it was read`(text: String) {
        #expect(Chipset(text)?.text == text)
    }

    @Test func `the short name of the usual one is the usual one`() {
        #expect(Chipset("pc") == Chipset(.i440fx))
        #expect(Chipset("virt") == nil)
    }

    @Test func `each family has its own versions`() {
        let offer = ["pc-q35-9.0", "pc-q35-8.2", "pc-i440fx-9.0", "q35"]
        #expect(Chipset.versions(of: .q35, in: offer) == ["9.0", "8.2"])
        #expect(Chipset.versions(of: .i440fx, in: offer) == ["9.0"])
    }
}

struct BootSequenceTests {
    private let configuration = Configuration([
        "boot": "order=net0;scsi0", "scsi0": "local-lvm:vm-1-disk-0,size=8G", "scsi1": "local-lvm:vm-1-disk-1,size=8G", "ide0": "none,media=cdrom",
        "ide2": "local-lvm:vm-1-cloudinit,media=cdrom", "net0": "virtio=BC:24:11:4A:7E:BB,bridge=vmbr0", "usb0": "spice", "usb1": "host=046d:c52b",
    ])

    @Test func `what is tried comes first, then what could be`() {
        let sequence = BootSequence(in: configuration)
        #expect(sequence.order == ["net0", "scsi0"])
        // Neither the cloud-init drive nor a USB port of SPICE starts anything.
        #expect(sequence.devices.map(\.id) == ["net0", "scsi0", "scsi1", "ide0", "usb1"])
    }

    @Test func `a device switched on is tried last`() {
        var sequence = BootSequence(in: configuration)
        sequence.turn("ide0", on: true)
        #expect(sequence.order == ["net0", "scsi0", "ide0"])
        sequence.turn("net0", on: false)
        #expect(sequence.order == ["scsi0", "ide0"])
    }

    @Test func `only what is tried has a place to change`() {
        var sequence = BootSequence(in: configuration)
        sequence.move("scsi0", to: 0)
        #expect(sequence.order == ["scsi0", "net0"])
        sequence.move("scsi1", to: 0)
        sequence.move("scsi0", to: 7)
        #expect(sequence.order == ["scsi0", "net0"])
    }

    @Test func `a device that is gone is not tried, nor sent`() {
        var changed = configuration
        changed["net0"] = nil
        var sequence = BootSequence(in: changed)
        #expect(sequence.order == ["scsi0"])
        sequence.turn("ide0", on: true)
        changed[.bootDevices] = sequence.order
        #expect(changed["boot"] == "order=scsi0;ide0")
    }

    @Test func `a machine that must not start from anything says so`() {
        var changed = configuration
        changed[.bootDevices] = []
        // Without the option, Proxmox would try what it usually does.
        #expect(changed["boot"] == "")
        #expect(BootSequence(in: changed).order.isEmpty)
    }
}

struct SystemFamilyTests {
    @Test func `every system Proxmox knows is in one family`() {
        let families = SystemFamily.allCases.flatMap(\.versions).map(\.value)
        #expect(Set(families) == Set(GuestSystem.virtualMachine.map(\.value)))
        #expect(Set(families).count == families.count)
    }

    @Test func `a system nobody knows is something else`() {
        #expect(SystemFamily(of: "win10") == .windows)
        #expect(SystemFamily(of: "win12") == .other)
    }
}

struct TypedTextTests {
    @Test func `names of machines`() {
        #expect(TypedText.hostName("web-1.lan") == "web-1.lan")
        for wrong in ["web_1", "-web", "web-", "web..lan", "été"] { #expect(TypedText.hostName(wrong) == nil) }
    }

    @Test func `addresses however they are separated`() {
        #expect(TypedText.addresses("1.1.1.1, 9.9.9.9;2606:4700:4700::1111") == "1.1.1.1 9.9.9.9 2606:4700:4700::1111")
        #expect(TypedText.addresses("fe80::1%eth0") == "fe80::1%eth0")
        for wrong in ["1.1.1", "1.1.1.256", "1.1.1.01", "dns.lan", "1.1.1.1 non", " "] { #expect(TypedText.addresses(wrong) == nil) }
    }

    @Test func `dates that exist`() {
        #expect(TypedText.moment("2026-2-8") == "2026-02-08")
        #expect(TypedText.moment("2026-12-28 8:30") == "2026-12-28T08:30:00")
        #expect(TypedText.moment("2006-06-17T16:01:21") == "2006-06-17T16:01:21")
        for wrong in ["2026-02-30", "2026-12-28 25:00", "28/12/2026", "demain"] { #expect(TypedText.moment(wrong) == nil) }
    }
}

struct PublicKeyTests {
    private static let line = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4f aris@macbook"

    /// A key made of these parts, the way OpenSSH packs them.
    private static func key(_ parts: Data...) -> String {
        let blob = parts.reduce(into: Data()) { blob, part in
            blob += withUnsafeBytes(of: UInt32(part.count).bigEndian) { Data($0) } + part
        }
        return "\(String(decoding: parts[0], as: UTF8.self)) \(blob.base64EncodedString())"
    }

    @Test func `a key says whose it is and which one it is`() throws {
        let key = try #require(PublicKey(Self.line))
        #expect(key.comment == "aris@macbook")
        #expect(key.kind == "Ed25519")
        // As `ssh-keygen -l` shows it.
        #expect(key.fingerprint == "SHA256:ZkAslGjFiUHdGf/WUL8rQvkib4PTvQatUV0OUQSncCA")
    }

    @Test func `the size of a key does not count what only pads it`() throws {
        let modulus = Data([0, 0xC3]) + Data(repeating: 7, count: 255)
        #expect(try #require(PublicKey(Self.key(Data("ssh-rsa".utf8), Data([1, 0, 1]), modulus))).kind == "RSA 2048")
        #expect(try #require(PublicKey(Self.key(Data("ecdsa-sha2-nistp256".utf8), Data("nistp256".utf8), Data([4])))).kind == "ECDSA 256")
    }

    @Test func `half a key is not a key`() {
        #expect(PublicKey(String(Self.line.prefix(60))) == nil)
        #expect(PublicKey("ssh-rsa " + Self.line.split(separator: " ")[1]) == nil)
        #expect(PublicKey("-----BEGIN OPENSSH PRIVATE KEY-----") == nil)
    }

    @Test func `adding a key and taking it away changes nothing`() {
        let before = "# à la main\nssh-ed25519 pas-une-cle\n"
        var ring = KeyRing(before)
        let isAdded = ring.add("  \(Self.line)\n\n")
        #expect(isAdded)
        #expect(ring.text == before + Self.line + "\n")
        ring.remove(at: 2)
        #expect(ring.text == before)
    }

    @Test func `a key goes in once, and never with a wrong one`() {
        var ring = KeyRing(Self.line)
        let isTaken = ring.add(Self.line.replacing("aris@macbook", with: "autre nom"))
        #expect(isTaken)
        #expect(ring.lines == [Self.line])
        let isWrongTaken = ring.add("\(Self.key(Data("ssh-dss".utf8), Data([1])))\nn’importe quoi")
        #expect(!isWrongTaken)
        #expect(ring.lines == [Self.line])
    }
}

struct CloudInitTests {
    @Test func `an address needs the length of its network`() {
        #expect(IPVersion.four.check(address: "192.168.1.5/24") == .valid)
        #expect(IPVersion.six.check(address: "2001:db8::5/64") == .valid)
        for wrong in ["192.168.1.5", "192.168.1.5/", "192.168.1.5/33", "192.168.1/24", "2001:db8::5/64"] { #expect(IPVersion.four.check(address: wrong) != .valid) }
    }

    @Test func `each version of IP is read apart`() {
        let configuration = Configuration(["ipconfig0": "gw=192.168.1.1,ip=192.168.1.5/24,ip6=auto", "ipconfig1": "ip6=dhcp"])
        #expect(CardAddress(.four, of: "net0", of: .virtualMachine, in: configuration) == .fixed("192.168.1.5/24", gateway: "192.168.1.1"))
        #expect(CardAddress(.six, of: "net0", of: .virtualMachine, in: configuration) == .automatic)
        #expect(CardAddress(.four, of: "net1", of: .virtualMachine, in: configuration) == .none)
        #expect(CardAddress(.six, of: "net1", of: .virtualMachine, in: configuration) == .dhcp)
    }

    /// The virtual machine 110, whose user file replaces what Proxmox writes.
    private func file() async throws -> MachineFile {
        let session = ServerSession(name: "aris", link: RecordedLink())
        await session.refresh()
        let file = MachineFile()
        await file.load(try #require(session.snapshot?.machine(110)), from: session)
        return file
    }

    @Test func `a part of cloud-init is replaced without touching the others`() async throws {
        let file = try await file()
        #expect(file[.user] == "local:snippets/home-lab-110-user.yaml")
        file[.network] = "local:snippets/reseau.yaml"
        file[.user] = ""
        #expect(file["cicustom"] == "network=local:snippets/reseau.yaml")
        file[.network] = ""
        #expect(file["cicustom"] == nil)
        file[.user] = "local:snippets/home-lab-110-user.yaml"
        #expect(file.edited.isEmpty)
    }

    @Test func `an address put back leaves nothing to send`() async throws {
        let file = try await file()
        file.write(.fixed("192.168.1.5/24", gateway: "192.168.1.1"), .four, of: "net0", of: .virtualMachine)
        #expect(file["ipconfig0"] == "ip=192.168.1.5/24,gw=192.168.1.1")
        // An empty gateway is none at all: Proxmox refuses `gw=`.
        file.write(.fixed("192.168.1.5/24", gateway: ""), .four, of: "net0", of: .virtualMachine)
        #expect(file["ipconfig0"] == "ip=192.168.1.5/24")
        file.write(.dhcp, .four, of: "net0", of: .virtualMachine)
        #expect(file.edited.isEmpty)
    }
}

/// Proxmox refuses a name with nothing after it, `user=`: what is emptied has to go.
struct EmptiedOptionTests {
    private func file(of id: Machine.ID) async throws -> MachineFile {
        let session = ServerSession(name: "aris", link: RecordedLink())
        await session.refresh()
        let file = MachineFile()
        await file.load(try #require(session.snapshot?.machine(id)), from: session)
        return file
    }

    @Test(arguments: [
        Setting<String>.cloudInitUser, .cloudInitPassword, .cloudInitKeys, .cloudInitFormat, .nameserver, .searchDomain, .hookScript, .stateStorage, .keyboard,
        .extraArguments, .displayClipboard, .virtualIOMMU, .memoryEncryption, .intelMemoryEncryption,
    ])
    func `a text that is emptied leaves nothing behind in a virtual machine`(setting: Setting<String>) async throws {
        let file = try await file(of: 110)
        file[setting] = "essai"
        #expect(file.edited == [setting.option])
        file[setting] = ""
        #expect(file.edited.isEmpty)
    }

    @Test(arguments: [Setting<String>.timezone, .entryPoint, .nameserver, .searchDomain, .hookScript])
    func `a text that is emptied leaves nothing behind in a container`(setting: Setting<String>) async throws {
        let file = try await file(of: 109)
        file[setting] = "essai"
        file[setting] = ""
        #expect(file.edited.isEmpty)
    }

    @Test func `an identity without a name only keeps its number`() async throws {
        let file = try await file(of: 110)
        file[.systemIdentity].manufacturer = "Dell"
        #expect(file["smbios1"]?.contains("manufacturer=RGVsbA==") == true)
        file[.systemIdentity].manufacturer = ""
        #expect(file.edited.isEmpty)
        file[.systemIdentity].uuid = ""
        #expect(file["smbios1"] == nil)
    }

    @Test func `variables that are all erased are gone`() async throws {
        let file = try await file(of: 109)
        file[.environment] = ["LANG=fr_FR.UTF-8"]
        file[.environment] = []
        #expect(file.edited.isEmpty)
    }
}

struct LeavingDiskTests {
    @Test func `a drive taken out of a running machine can be kept`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink())
        await session.refresh()
        let machine = try #require(session.snapshot?.machine(110))
        let file = MachineFile()
        await file.load(machine, from: session)
        #expect(file.leaving(where: \.isCloudInit) == nil)

        // Applied, and waiting for a restart.
        file["ide2"] = nil
        await file.apply(to: machine, in: session)
        #expect(file.waiting == ["ide2"])
        file.keep(try #require(file.leaving(where: \.isCloudInit)))
        await file.apply(to: machine, in: session)
        #expect(file.refusal == nil)
        #expect(file.waiting.isEmpty)
        #expect(file.configuration.disk("ide2")?.isCloudInit == true)
    }
}

struct OptionsPageTests {
    /// The search shows each setting once, and scrolls to it by its name.
    @Test(arguments: [Machine.Kind.virtualMachine, .container])
    func `no setting is described twice`(kind: Machine.Kind) {
        let entries = OptionsPage.entries(for: kind) + DisplayBlock.entries(for: kind) + FirmwareBlock.entries(for: kind)
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test func `rows of cards leave as few holes as they can`() {
        #expect(EvenRows.columns(for: 6, upTo: 6) == 6)
        #expect(EvenRows.columns(for: 6, upTo: 5) == 3)
        #expect(EvenRows.columns(for: 8, upTo: 6) == 4)
        #expect(EvenRows.columns(for: 4, upTo: 3) == 2)
        // Seven only fill a row of one or of seven.
        #expect(EvenRows.columns(for: 7, upTo: 6) == 4)
        #expect(EvenRows.columns(for: 2, upTo: 6) == 2)
    }

    @Test func `time zones are found by region`() throws {
        let europe = try #require(TimezoneRegion.all.first { $0.name == "Europe" })
        #expect(europe.zones.contains("Europe/Paris"))
        #expect(TimezoneRegion.city(of: "America/Argentina/Buenos_Aires") == "Argentina, Buenos Aires")
    }

    @Test func `a snippet is a file on a storage`() {
        let name = SnippetName("local:snippets/hook.sh")
        #expect((name.file, name.storage) == ("hook.sh", "local"))
    }
}

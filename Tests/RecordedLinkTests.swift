import Foundation
import ProxmoxKit
import Testing
@testable import Trame

/// The copy stands in for Proxmox while the interface is tried: what it does has to be what Proxmox would do.
@Suite(.timeLimit(.minutes(1)))
struct RecordedLinkTests {
    /// Its jobs are over as soon as they have started.
    private let link: any ServerLink = RecordedLink(pace: 0)

    private func machine(_ id: Machine.ID) async throws -> Machine {
        try #require(try await link.snapshot().machines.first { $0.id == id })
    }

    private func setup(_ id: Machine.ID) async throws -> MachineSetup {
        try await link.setup(of: machine(id))
    }

    private func storage(_ name: String) async throws -> Storage {
        try #require(try await link.snapshot().storages.first { $0.name == name })
    }

    private func volumes(on name: String) async throws -> [Volume] {
        try await link.volumes(on: storage(name))
    }

    /// Returns why the job failed, `nil` when it did not.
    @discardableResult
    private func run(_ job: MachineJob, on id: Machine.ID) async throws -> String? {
        try await link.outcome(of: link.launch(job, on: machine(id))).failure
    }

    @discardableResult
    private func change(_ id: Machine.ID, _ edit: (inout Configuration) -> Void) async throws -> MachineSetup {
        let (machine, setup) = (try await machine(id), try await setup(id))
        var next = setup.next
        edit(&next)
        if let task = try await link.apply(ConfigurationChange(from: setup.next, to: next), to: machine, digest: setup.digest) {
            #expect(try await link.outcome(of: task) == .succeeded)
        }
        return try await link.setup(of: machine)
    }

    // What was read

    @Test func `reading gives what the server answered`() async throws {
        let snapshot = try await link.snapshot()
        #expect(snapshot.machines.map(\.name) == ["accueil-web", "vitrine-web", "labo-intranet-dev", "home-lab"])
        #expect(snapshot.machines.map(\.limits.disk) == [2_040_373_248, 4_294_967_296, 33_636_024_320, 85_899_345_920])
        #expect(snapshot.storages.map(\.usage?.used) == [34_377_461_760, 46_614_402_459])
        guard case .online(let load) = snapshot.nodes.first?.state else {
            Issue.record("expected the host to be on")
            return
        }
        #expect(load.memory.used == 12_632_784_896)
        #expect(try await setup(110).next["scsi0"] == "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1")
        #expect(try await link.addresses(of: machine(109)) == ["192.168.1.46"])
        #expect(try await link.nextMachineID() == 101)
    }

    @Test func `nothing is made up about what is started in the copy`() async throws {
        try await run(.power(.start), on: 108)
        let machine = try await machine(108)
        #expect(machine.load?.memory == 0)
        #expect(machine.load?.disk == nil)
        #expect(try await link.history(of: machine, over: .hour).isEmpty)
        await #expect(throws: ProxmoxError.rejected("Ce relevé ne contient que la dernière heure.")) { try await link.history(of: machine, over: .day) }
    }

    // Making a machine

    private let template = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"

    private func order(_ id: Machine.ID, from template: Volume.ID? = nil, _ options: [String: String], startsAfter: Bool = false, access: RootAccess = RootAccess()) -> MachineOrder {
        let base: MachineOrder.Base = template.map { .container(template: $0, access: access) } ?? .virtualMachine
        return MachineOrder(id: id, node: "aris", base: base, configuration: Configuration(options), startsAfter: startsAfter)
    }

    /// Returns why it could not be made, `nil` when it was. A refusal is thrown.
    @discardableResult
    private func make(_ order: MachineOrder) async throws -> String? {
        guard case .failed(let reason) = try await link.outcome(of: link.create(order)) else { return nil }
        return reason
    }

    /// The last task of a machine, once it is over. Another one had the number 101 before, and its tasks are still there.
    private func lastTask(of id: Machine.ID) async throws -> (kind: String, outcome: TaskOutcome, log: [String]) {
        let task = try #require(try await link.tasks(of: machine(id)).first)
        return (task.kind, try await link.outcome(of: task.id), try await link.log(of: task.id))
    }

    @Test func `a container is made of its template, then starts`() async throws {
        let options = ["cmode": "shell", "hostname": "web", "net0": "name=eth0,bridge=vmbr0,ip=dhcp", "rootfs": "local-lvm:8", "mp0": "local-lvm:4,mp=/data", "unprivileged": "1"]
        let task = try await link.create(order(101, from: template, options, startsAfter: true))
        #expect(try await link.outcome(of: task) == .succeeded)
        let made = try await setup(101).next
        #expect(made["rootfs"] == "local-lvm:vm-101-disk-0,size=8G")
        #expect(made["mp0"] == "local-lvm:vm-101-disk-1,mp=/data,size=4G")
        #expect(made["net0"]?.wholeMatch(of: /name=eth0,bridge=vmbr0,hwaddr=BC:24:11(:[0-9A-F]{2}){3},ip=dhcp,type=veth/) != nil)
        #expect(["arch", "cmode", "memory", "ostype", "swap", "unprivileged"].map { made[$0] } == ["amd64", "shell", "512", "debian", "512", "1"])

        let log = try await link.log(of: task)
        #expect(log.contains("extracting archive '/var/lib/vz/template/cache/debian-13-standard_13.6-1_amd64.tar.zst'"))
        #expect(log.contains { $0.wholeMatch(of: /done: SHA256:[A-Za-z0-9+\/]{43} root@web/) != nil })

        // A task of its own, that has begun by the time the first is over.
        let start = try await lastTask(of: 101)
        #expect(start.kind == "vzstart")
        #expect(start.outcome == .succeeded)
        #expect(try await machine(101).load != nil)
        #expect(try await machine(101).lock == nil)
    }

    @Test func `a virtual machine is made with its disks, its cards and an identity`() async throws {
        let options = [
            "bios": "ovmf", "cores": "2", "efidisk0": "local-lvm:1,efitype=4m,pre-enrolled-keys=1", "ide2": "local:iso/debian-12.8.0-amd64-netinst.iso,media=cdrom",
            "memory": "2048", "name": "essai", "net0": "virtio,bridge=vmbr0,firewall=1", "ostype": "l26", "scsi0": "local-lvm:32,discard=on,ssd=1",
        ]
        #expect(try await make(order(101, options)) == nil)
        let made = try await setup(101).next
        #expect(made["efidisk0"] == "local-lvm:vm-101-disk-0,efitype=4m,ms-cert=2023k,pre-enrolled-keys=1,size=4M")
        #expect(made["scsi0"] == "local-lvm:vm-101-disk-1,discard=on,size=32G,ssd=1")
        #expect(made["ide2"] == "local:iso/debian-12.8.0-amd64-netinst.iso,media=cdrom,size=631M")
        #expect(made["net0"]?.wholeMatch(of: /virtio=BC:24:11(:[0-9A-F]{2}){3},bridge=vmbr0,firewall=1/) != nil)
        #expect(made["boot"] == "order=scsi0;ide2;net0")
        for option in ["meta", "smbios1", "vmgenid"] { #expect(made[option] != nil, "\(option) is missing") }
        #expect(try await machine(101).state == .stopped)
        let task = try await lastTask(of: 101)
        #expect(task.kind == "qmcreate")
        #expect(task.log.contains("scsi0: successfully created disk 'local-lvm:vm-101-disk-1,discard=on,size=32G,ssd=1'"))
    }

    @Test func `a new Windows keeps the chipset of the day it was made`() async throws {
        #expect(try await make(order(101, ["machine": "q35", "ostype": "win11", "scsi0": "local-lvm:64", "tpmstate0": "local-lvm:1,version=v2.0"])) == nil)
        #expect(try await setup(101).next["machine"] == "pc-q35-9.2+pve1")
        #expect(try await setup(101).next["tpmstate0"] == "local-lvm:vm-101-disk-1,size=4M,version=v2.0")
        #expect(try await make(order(102, ["ostype": "l26", "machine": "q35"])) == nil)
        #expect(try await setup(102).next["machine"] == "q35")
    }

    @Test func `a machine being made is there and locked, with nothing else to say`() async throws {
        let slow = RecordedLink(pace: 60)
        let task = try await slow.create(order(101, ["name": "essai", "scsi0": "local-lvm:8"], startsAfter: true))
        let machine = try #require(await slow.snapshot().machines.first { $0.id == 101 })
        #expect(machine.lock == "create")
        #expect(machine.state == .unknown)
        #expect(machine.name == "VM 101")
        #expect(await slow.nextMachineID() == 102)

        try await slow.interrupt(task)
        #expect(try await slow.outcome(of: task) == .failed("unable to create VM 101 - received interrupt"))
        #expect(await slow.snapshot().machines.contains { $0.id == 101 } == false)
        #expect(await slow.server.storages.disks(of: 101).isEmpty)
        #expect(await slow.nextMachineID() == 101)
    }

    @Test(arguments: [
        (99, ["memory": "8"], "Parameter verification failed.\nmemory: value must have a minimum value of 16\nvmid: value must have a minimum value of 100"),
        (101, ["couleur": "orange"], "Parameter verification failed.\ncouleur: property is not defined in schema and the schema does not allow additional properties"),
        (110, [:], "VM 110 already exists on node 'aris'"),
        (101, ["mp0": "local:4,mp=/data"], "Parameter verification failed.\nstorage: storage 'local' does not support container directories"),
        (101, ["mp0": "nas:4,mp=/data"], "storage 'nas' does not exist"),
        (101, ["net0": "bridge=vmbr0"], "Parameter verification failed.\nnet0: invalid format - format error\nnet0.name: property is missing and it is not optional"),
    ])
    func `an order that makes no sense is refused, and nothing is made`(id: Machine.ID, options: [String: String], reason: String) async throws {
        let volumes = try await volumes(on: "local-lvm")
        await #expect(throws: ProxmoxError.rejected(reason)) {
            try await make(order(id, from: template, options.merging(["rootfs": "local-lvm:8"]) { given, _ in given }))
        }
        #expect(try await link.snapshot().machines.count == 4)
        #expect(try await self.volumes(on: "local-lvm") == volumes)
    }

    @Test func `nobody gets in with too short a password or half a key`() async throws {
        let options = ["rootfs": "local-lvm:8"]
        await #expect(throws: ProxmoxError.rejected("Parameter verification failed.\npassword: value must be at least 5 characters long")) {
            try await make(order(101, from: template, options, access: RootAccess(password: "abcd")))
        }
        await #expect(throws: ProxmoxError.rejected("SSH public key validation error")) {
            try await make(order(101, from: template, options, access: RootAccess(keys: ["ssh-ed25519 AAAAC3NzaC1lZDI1"])))
        }
        #expect(try await make(order(101, from: template, options, access: RootAccess(password: "abcde"))) == nil)
    }

    @Test(arguments: [
        ("local:vztmpl/debian-14.tar.zst", "8", "volume 'local:vztmpl/debian-14.tar.zst' does not exist"),
        ("local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst", "0.25", "failed: exit code 2"),
    ])
    func `a container that cannot be made leaves nothing behind`(template: Volume.ID, size: String, reason: String) async throws {
        let used = try await storage("local-lvm").usage?.used
        let task = try await link.create(order(101, from: template, ["rootfs": "local-lvm:\(size)"]))
        guard case .failed(let told) = try await link.outcome(of: task) else {
            Issue.record("expected it to fail")
            return
        }
        #expect(told.hasPrefix("unable to create CT 101 - "))
        #expect(told.hasSuffix(reason))
        #expect(try await link.log(of: task).contains("  Logical volume \"vm-101-disk-0\" successfully removed."))
        #expect(try await link.snapshot().machines.count == 4)
        #expect(try await storage("local-lvm").usage?.used == used)
        #expect(try await link.nextMachineID() == 101)
    }

    @Test func `a machine whose start fails has been made all the same`() async throws {
        #expect(try await make(order(101, ["cores": "16", "scsi0": "local-lvm:8"], startsAfter: true)) == nil)
        #expect(try await lastTask(of: 101).outcome == .failed("MAX 12 vcpus allowed per VM on this node"))
        #expect(try await machine(101).state == .stopped)
        #expect(try await machine(101).lock == nil)

        try await change(101) {
            $0[.cores] = 2
            $0["ide2"] = "local:iso/kali-linux.iso,media=cdrom"
        }
        #expect(try await link.outcome(of: link.delete("local:iso/kali-linux.iso", from: storage("local"))) == .succeeded)
        #expect(try await run(.power(.start), on: 101) == "volume 'local:iso/kali-linux.iso' does not exist")
    }

    // Fetching a system

    @Test func `the catalogue has what Proxmox gave, sorted by name`() async throws {
        let templates = try await link.containerTemplates(for: "aris")
        #expect(templates.count { $0.section != "turnkeylinux" } == 20)
        #expect(Set(templates.map(\.id)).count == templates.count)
        let debian = try #require(templates.first { $0.id == "debian-13-standard_13.6-1_amd64.tar.zst" })
        #expect((debian.package, debian.version, debian.system, debian.section) == ("debian-13-standard", "13.6-1", "debian-13", "system"))
        let nextcloud = try #require(templates.first { $0.package == "turnkey-nextcloud" })
        #expect((nextcloud.id, nextcloud.version) == ("debian-13-turnkey-nextcloud_19.1.1-1_amd64.tar.zst", "19.1.1"))
        #expect(nextcloud.details == "TurnKey Nextcloud - Share files, music, calendar")
    }

    @Test func `a template is fetched, and a container can be made of it`() async throws {
        let entry = try #require(try await link.containerTemplates(for: "aris").first { $0.package == "ubuntu-26.04-standard" })
        let (download, local) = (SystemDownload.template(entry.id), try await storage("local"))
        let task = try await link.fetch(download, to: local)
        #expect(try await link.outcome(of: task) == .succeeded)
        let log = try await link.log(of: task)
        #expect(log.contains(" 32768K ........ ........ ........ ........ 44% 28.1M 3s"))
        #expect(log.contains("calculating checksum...OK, checksum verified"))
        #expect(try await storage("local").usage?.used == 34_377_461_760 + 152_000_000)
        #expect(try await make(order(101, from: download.volume(on: local), ["rootfs": "local-lvm:4"])) == nil)
        #expect(try await setup(101).next["ostype"] == "ubuntu")

        // Once more: Proxmox sees that it has it.
        #expect(try await link.outcome(of: link.fetch(download, to: local)) == .succeeded)
        #expect(try await storage("local").usage?.used == 34_377_461_760 + 152_000_000)
        await #expect(throws: ProxmoxError.rejected("storage 'local-lvm' does not support templates")) { try await link.fetch(download, to: storage("local-lvm")) }
        await #expect(throws: ProxmoxError.rejected("Parameter verification failed.\ntemplate: no such template")) { try await link.fetch(.template("debian-99"), to: local) }
    }

    private func file(at address: String) async throws -> RemoteFile {
        try await link.remoteFile(at: #require(URL(string: address)), seenFrom: "aris")
    }

    @Test func `an installer is found at its address, then fetched once`() async throws {
        let file = try await file(at: "https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.6.0-amd64-netinst.iso")
        #expect(file.name == "debian-13.6.0-amd64-netinst.iso")
        let local = try await storage("local")
        #expect(try await link.outcome(of: link.fetch(.installer(file), to: local)) == .succeeded)
        #expect(try await volumes(on: "local").first?.name == file.name)
        #expect(try await volumes(on: "local").first?.size == file.size)
        #expect(try await link.outcome(of: link.fetch(.installer(file), to: local)) == .failed("refusing to override existing file '/var/lib/vz/template/iso/\(file.name)'"))
    }

    @Test(arguments: [
        ("https://cdimage.debian.org/debian-cd/debian-13.6.0.torrent", "'404 Not Found'", "ERROR 404: Not Found."),
        ("https://exemple.fr/systeme.iso", "'500 Can't connect to exemple.fr:443 (Name or service not known)'", "wget: unable to resolve host address 'exemple.fr'"),
    ])
    func `what is not on the web cannot be fetched`(address: String, answer: String, end: String) async throws {
        await #expect(throws: ProxmoxError.rejected("invalid server response: \(answer)")) { try await file(at: address) }
        // Somebody who goes on all the same is told by the task.
        let file = RemoteFile(address: try #require(URL(string: address)), name: "systeme.iso", size: nil)
        guard case .failed(let reason) = try await link.outcome(of: link.fetch(.installer(file), to: storage("local"))) else {
            Issue.record("expected it to fail")
            return
        }
        #expect(reason.hasPrefix("download failed: "))
        #expect(reason.hasSuffix(end))
        #expect(try await volumes(on: "local").contains { $0.name == "systeme.iso" } == false)
    }

    @Test func `a fetch that is interrupted leaves no file, and its log stops there`() async throws {
        let slow = RecordedLink(pace: 60)
        let (file, local) = (try await file(at: "https://releases.ubuntu.com/26.04/ubuntu-26.04-live-server-amd64.iso"), try await storage("local"))
        let task = try await slow.fetch(.installer(file), to: local)
        try await slow.interrupt(task)
        #expect(try await slow.outcome(of: task) == .failed("download failed: received interrupt"))
        #expect(try await slow.log(of: task) == ["Copie locale : rien n’est envoyé au serveur.", "TASK ERROR: download failed: received interrupt"])
        #expect(await slow.volumes(on: local).contains { $0.name == file.name } == false)
        await #expect(throws: ProxmoxError.rejected("Parameter verification failed.\nupid: no such task")) {
            try await slow.interrupt(TaskID(parsing: "UPID:aris:00000000:00000000:00000000:download:x:root@pam:"))
        }
        // One that is over stays as it is.
        let start = try await link.launch(.power(.start), on: machine(108))
        #expect(try await link.outcome(of: start) == .succeeded)
        try await link.interrupt(start)
        #expect(try await link.outcome(of: start) == .succeeded)
    }

    // Changing a machine

    @Test(arguments: [
        (109, "detected modified configuration - file changed by other user? Try again."), (110, "checksum mismatch (file change by other user?)"),
    ])
    func `a change to what is no longer there is refused`(id: Machine.ID, reason: String) async throws {
        let (machine, old) = (try await machine(id), try await setup(id))
        try await change(id) { $0[.startsAtBoot] = false }
        var next = old.next
        next[.isProtected] = true
        await #expect(throws: ProxmoxError.rejected(reason)) {
            try await link.apply(ConfigurationChange(from: old.next, to: next), to: machine, digest: old.digest)
        }
    }

    @Test func `a running virtual machine keeps its processor and its memory until it has been off`() async throws {
        let setup = try await change(110) {
            $0[.cores] = 4
            $0[.memory] = 8 << 30
            $0[.name(of: .virtualMachine)] = "memoire"
        }
        #expect(setup.waiting == ["cores", "memory"])
        #expect(try await machine(110).name == "memoire")
        #expect(try await machine(110).limits.cores == 6)
        try await run(.power(.reboot), on: 110)
        #expect(try await self.setup(110).waiting.isEmpty)
        #expect(try await machine(110).limits.cores == 4)
    }

    /// As they are on a machine whose cards, disks and USB devices can come and go, which is the usual.
    @Test(arguments: [
        ("cpuunits", "200", false), ("ciuser", "aris", false), ("usb0", "spice", false), ("net0", "virtio=BC:24:11:4A:7E:BB,bridge=vmbr1", false),
        ("vga", "std", true), ("bios", "seabios", true), ("numa", "1", true), ("hostpci0", "0000:01:00", true),
        // It has no balloon at all: that one cannot be added while it runs.
        ("balloon", "4096", true),
        ("agent", "enabled=1,fstrim_cloned_disks=1", false), ("agent", "enabled=1,type=isa", true),
        ("scsi0", "local-lvm:vm-110-disk-1,backup=0,discard=on,size=80G,ssd=1", false), ("scsi0", "local-lvm:vm-110-disk-1,discard=on,size=80G", true),
        ("sata0", "local-lvm:8", true), ("ide2", "none,media=cdrom", false),
    ])
    func `what can be plugged live does not wait`(option: String, value: String, waits: Bool) async throws {
        #expect(try await change(110) { $0[option] = value }.waiting == (waits ? [option] : []))
    }

    @Test func `a running container takes almost everything at once`() async throws {
        let setup = try await change(109) {
            $0[.cores] = 4
            $0[.memory] = 8 << 30
            $0[.name(of: .container)] = "intranet"
            $0[.allowsFUSE] = true
            $0["mp0"] = "local-lvm:8,mp=/data"
        }
        #expect(setup.waiting == ["features", "hostname", "mp0"])
        #expect(try await machine(109).limits.memory == 8 << 30)
    }

    @Test func `a disk is made, unplugged, plugged in again and destroyed`() async throws {
        let volume = "local-lvm:vm-110-disk-2"
        #expect(try await change(110) { $0["scsi1"] = "local-lvm:32,ssd=1" }.current["scsi1"] == "\(volume),size=32G,ssd=1")
        #expect(try await volumes(on: "local-lvm").contains { $0.id == volume && $0.size == 32 << 30 })
        #expect(try await change(110) { $0["scsi1"] = nil }.current["unused0"] == volume)
        #expect(try await change(110) { $0["scsi3"] = volume }.current.disks.map(\.id) == ["scsi0", "scsi3", "ide2", "efidisk0"])
        try await change(110) { $0["scsi3"] = nil }
        try await change(110) { $0["unused0"] = nil }
        #expect(try await volumes(on: "local-lvm").contains { $0.id == volume } == false)
    }

    @Test func `a drive on a bus that takes nothing live comes and goes with a restart`() async throws {
        #expect(try await change(110) { $0["ide2"] = nil }.waiting == ["ide2"])
        #expect(try await volumes(on: "local-lvm").contains { $0.id == "local-lvm:vm-110-cloudinit" })
        try await run(.power(.stop), on: 110)
        #expect(try await volumes(on: "local-lvm").contains { $0.id == "local-lvm:vm-110-cloudinit" } == false)
        #expect(try await change(110) { $0["ide0"] = "local-lvm:cloudinit" }.current["ide0"] == "local-lvm:vm-110-cloudinit,media=cdrom")
        #expect(try await change(110) { $0["tpmstate0"] = "local-lvm:1,version=v2.0" }.current["tpmstate0"] == "local-lvm:vm-110-disk-2,size=4M,version=v2.0")
    }

    @Test func `a card gets a hardware address of its own`() async throws {
        let setup = try await change(109) { $0["net1"] = "name=eth1,bridge=vmbr1,ip=dhcp" }
        let card = try #require(setup.current.networkCards(in: .container).last)
        #expect(card.bridge == "vmbr1")
        #expect(card.hardwareAddress?.hasPrefix("BC:24:11:") == true)
    }

    @Test(arguments: [
        (110, "net0", "virtio,bridge=vmbr9", "Parameter verification failed.\nnet0: bridge 'vmbr9' does not exist"),
        (110, "scsi1", "local:32", "Parameter verification failed.\nstorage: storage 'local' does not support vm images"),
        (109, "mp0", "local:8,mp=/data", "storage 'local' does not allow content type 'rootdir' (Container)"),
        (110, "scsi1", "local-lvm:vm-110-disk-9", "volume local-lvm:vm-110-disk-9 does not exist"),
        (110, "ide0", "local-lvm:cloudinit", "ide0 - cloud-init drive is already attached at 'ide2'"),
        (110, "memory", "8", "Parameter verification failed.\nmemory: invalid format - format error\nmemory.current: value must have a minimum value of 16"),
        // Proxmox VE 9 has this one, the server does not.
        (110, "allow-ksm", "0", "Parameter verification failed.\nallow-ksm: property is not defined in schema and the schema does not allow additional properties"),
    ])
    func `what Proxmox refuses is refused in its words, and nothing changes`(id: Machine.ID, option: String, value: String, reason: String) async throws {
        let (before, volumes) = (try await setup(id), try await volumes(on: "local-lvm"))
        await #expect(throws: ProxmoxError.rejected(reason)) { try await change(id) { $0[option] = value } }
        #expect(try await setup(id) == before)
        #expect(try await self.volumes(on: "local-lvm") == volumes)
    }

    // Jobs

    @Test func `a job leaves its trace among the tasks`() async throws {
        let machine = try await machine(108)
        let task = try await link.launch(.power(.start), on: machine)
        #expect(try await link.outcome(of: task) == .succeeded)
        let record = try #require(try await link.tasks(of: machine).first)
        #expect(record.id == task)
        #expect(record.kind == "vzstart")
        #expect(try await link.log(of: task) == ["Copie locale : rien n’est envoyé au serveur.", "TASK OK"])
    }

    @Test func `a machine does one thing at a time`() async throws {
        let slow = RecordedLink(pace: 60)
        let machine = try await machine(110)
        let backup = try await slow.launch(.backUp(BackupOptions(storage: "local")), on: machine)
        #expect(await slow.snapshot().machines.last?.lock == "backup")
        #expect(try await slow.log(of: backup) == ["Copie locale : rien n’est envoyé au serveur."])
        await #expect(throws: ProxmoxError.rejected("VM is locked (backup)")) { try await slow.launch(.power(.stop), on: machine) }
    }

    @Test func `cutting the power ends a shutdown that hangs`() async throws {
        let slow = RecordedLink(pace: 0.2)
        let machine = try await machine(110)
        let shutdown = try await slow.launch(.power(.shutdown), on: machine)
        let stop = try await slow.launch(.power(.stop), on: machine)
        #expect(try await slow.outcome(of: shutdown) == .failed("received interrupt"))
        #expect(try await slow.outcome(of: stop) == .succeeded)
        #expect(await slow.snapshot().machines.last?.state == .stopped)
    }

    @Test func `asleep, a virtual machine only goes on from where it was`() async throws {
        try await change(110) { $0[.cores] = 4 }
        try await run(.power(.hibernate), on: 110)
        #expect(try await machine(110).state == .stopped)
        #expect(try await machine(110).lock == "suspended")
        await #expect(throws: ProxmoxError.rejected("VM is locked (suspended)")) { try await run(.power(.stop), on: 110) }

        try await run(.power(.resume), on: 110)
        #expect(try await machine(110).lock == nil)
        // It has not been off: what was waiting still is.
        #expect(try await setup(110).waiting == ["cores"])
        #expect(try await volumes(on: "local-lvm").contains { $0.id.contains("-state-") } == false)
    }

    @Test func `snapshots know which one they come from`() async throws {
        try await run(.takeSnapshot(name: "avant", notes: "", keepsMemory: false), on: 109)
        #expect(try await link.snapshots(of: machine(109)).map(\.parent) == ["pre-sso-1a2b3c4d", nil])
        #expect(try await run(.takeSnapshot(name: "avant", notes: "", keepsMemory: false), on: 109) == "snapshot name 'avant' already used")

        try await change(109) { $0[.memory] = 2 << 30 }
        try await run(.restoreSnapshot("avant"), on: 109)
        #expect(try await machine(109).state == .stopped)
        #expect(try await machine(109).limits.memory == 4 << 30)

        try await run(.deleteSnapshot("pre-sso-1a2b3c4d"), on: 109)
        #expect(try await link.snapshots(of: machine(109)).map(\.parent) == [nil])
    }

    @Test func `a clone has its own disks, cards and identity`() async throws {
        try await run(.clone(CloneOptions(id: 101, name: "copie")), on: 110)
        #expect(try await machine(101).name == "copie")
        #expect(try await machine(101).state == .stopped)
        let (original, clone) = (try await setup(110).next, try await setup(101).next)
        #expect(clone.disks.map(\.id) == original.disks.map(\.id))
        #expect(clone.disks.allSatisfy { $0.volume.contains("vm-101-") })
        #expect(clone.networkCards(in: .virtualMachine).map(\.hardwareAddress) != original.networkCards(in: .virtualMachine).map(\.hardwareAddress))
        #expect(clone["smbios1"] != original["smbios1"])
        await #expect(throws: ProxmoxError.rejected("Cannot do full clones on a running container without snapshots")) {
            try await run(.clone(CloneOptions(id: 102, name: "autre")), on: 100)
        }
    }

    @Test func `the clone of a template only takes what differs from it`() async throws {
        try await run(.clone(CloneOptions(id: 101, name: "modele")), on: 108)
        try await run(.convertToTemplate, on: 101)
        #expect(try await machine(101).state == .template)
        let used = try await storage("local-lvm").usage?.used
        try await run(.clone(CloneOptions(id: 102, name: "liee", isFull: false)), on: 101)
        #expect(try await storage("local-lvm").usage?.used == used)
        await #expect(throws: ProxmoxError.rejected("you can't start a CT if it's a template")) { try await run(.power(.start), on: 101) }
    }

    @Test func `a machine that is deleted takes its disks along, and leaves its backups`() async throws {
        let deletion = MachineJob.delete(forgets: true, destroysUnlistedDisks: false)
        await #expect(throws: ProxmoxError.rejected("unable to destroy CT 109 - container is running")) { try await run(deletion, on: 109) }
        try await run(.power(.stop), on: 109)
        try await change(109) { $0[.isProtected] = true }
        await #expect(throws: ProxmoxError.rejected("can't remove CT 109 - protection mode enabled")) { try await run(deletion, on: 109) }
        try await change(109) { $0[.isProtected] = false }
        try await run(deletion, on: 109)
        #expect(try await link.snapshot().machines.map(\.id) == [100, 108, 110])
        #expect(try await volumes(on: "local-lvm").contains { $0.machine == 109 } == false)
        #expect(try await volumes(on: "local").contains { $0.machine == 109 })
    }

    @Test func `a disk moves to another storage, and the original stays unplugged unless it goes`() async throws {
        let nas = Storage(id: "aris/nas", name: "nas", node: "aris", isShared: false, usage: Usage(used: 0, total: 1 << 40), accepts: [.virtualMachineDisk])
        let link = RecordedLink(pace: 0, with: [nas])
        let machine = try await machine(110)
        _ = try await link.outcome(of: link.launch(.moveDisk("scsi0", to: "nas", deletesOriginal: false), on: machine))
        #expect(try await link.setup(of: machine).current["scsi0"] == "nas:vm-110-disk-0,discard=on,size=80G,ssd=1")
        #expect(try await link.setup(of: machine).current["unused0"] == "local-lvm:vm-110-disk-1")
        let move = try await link.launch(.moveDisk("efidisk0", to: "nas", deletesOriginal: true), on: machine)
        #expect(try await link.outcome(of: move) == .succeeded)
        #expect(await link.server.storages["local-lvm:vm-110-disk-0"] == nil)
        await #expect(throws: ProxmoxError.rejected("you can't move to the same storage with same format")) {
            try await link.launch(.moveDisk("scsi0", to: "nas", deletesOriginal: true), on: machine)
        }
    }

    @Test func `a disk changes hands`() async throws {
        try await run(.power(.stop), on: 109)
        try await change(109) { $0["mp0"] = "local-lvm:8,mp=/data" }
        try await run(.giveDisk("mp0", to: 108, slot: "mp1"), on: 109)
        #expect(try await setup(109).next["mp0"] == nil)
        #expect(try await setup(108).next["mp1"] == "local-lvm:vm-108-disk-1,mp=/data,size=8G")
        try await run(.growDisk("mp1", to: 16 << 30), on: 108)
        #expect(try await setup(108).next.disk("mp1")?.size == 16 << 30)
    }

    @Test func `a backup brings a machine back as it was`() async throws {
        try await run(.backUp(BackupOptions(storage: "local", notes: "avant\nla mise à jour", isProtected: true)), on: 108)
        let backup = try #require(try await volumes(on: "local").first)
        #expect(backup.notes == "avant")
        #expect(try await link.notes(on: backup.id, of: storage("local")) == "avant\nla mise à jour")
        #expect(try await link.configuration(in: backup.id, on: "aris").contains("\nhostname: vitrine-web\n"))

        try await change(108) { $0[.name(of: .container)] = "autre" }
        try await run(.restoreBackup(backup.id, to: .sameMachine), on: 108)
        #expect(try await machine(108).name == "vitrine-web")
        let deletion = try await link.outcome(of: link.delete(backup.id, from: storage("local")))
        #expect(deletion == .failed("cannot remove protected volume 'backup/\(backup.name)' on 'local'"))
    }

    @Test(arguments: [true, false])
    func `a backup also comes back beside the machine, which goes on`(keepsAddresses: Bool) async throws {
        #expect(try await run(.backUp(BackupOptions(storage: "local")), on: 110) == nil)
        let backup = try #require(try await volumes(on: "local").first)
        let job = MachineJob.restoreBackup(backup.id, to: .newMachine(101, keepsAddresses: keepsAddresses))
        #expect(try await run(job, on: 110) == nil)
        #expect(try await machine(110).load != nil)
        #expect(try await machine(101).state == .stopped)
        #expect(try await machine(101).lock == nil)
        let (original, other) = (try await setup(110).next, try await setup(101).next)
        #expect(other.disks.map(\.id) == original.disks.map(\.id))
        #expect(other.disks.allSatisfy { $0.volume.contains("vm-101-") })
        #expect((other["net0"] == original["net0"]) == keepsAddresses)
        #expect((other["smbios1"] == original["smbios1"]) == keepsAddresses)
        #expect(other["vmgenid"] != original["vmgenid"])
        await #expect(throws: ProxmoxError.rejected("unable to restore VM 101 - VM 101 already exists on node 'aris'")) { try await run(job, on: 110) }
    }

    /// The server did not say what is in this one: it gives the machine as it is today.
    @Test func `the backup the server had comes back beside its machine too`() async throws {
        let backup = "local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst"
        #expect(try await run(.restoreBackup(backup, to: .newMachine(101, keepsAddresses: false)), on: 109) == nil)
        #expect(try await machine(101).name == "labo-intranet-dev")
        #expect(try await setup(101).next["rootfs"] == "local-lvm:vm-101-disk-0,size=32G")
        #expect(try await link.snapshots(of: machine(101)).isEmpty)
        #expect(try await link.snapshots(of: machine(109)).count == 1)
        await #expect(throws: ProxmoxError.rejected("can't overwrite running container")) { try await run(.restoreBackup(backup, to: .sameMachine), on: 109) }
    }

    @Test func `a backup that does not fit fails, and leaves nothing behind`() async throws {
        #expect(try await run(.backUp(BackupOptions(storage: "local")), on: 110) == nil)
        let used = try await storage("local").usage?.used
        #expect(try await run(.backUp(BackupOptions(storage: "local")), on: 110) == "job errors")
        #expect(try await storage("local").usage?.used == used)
    }

    // The firewall and the rights

    @Test func `a new rule goes first, and a rule is known by its place`() async throws {
        let machine = try await machine(109)
        func make(_ change: FirewallChange) async throws { try await link.parts.firewall.change(change, of: .machine(machine), digests: .init()) }
        #expect(try await link.parts.firewall.firewall(of: .machine(machine)).rules.isEmpty)
        for macro in ["SSH", "HTTPS", "Ping"] { try await make(.addRule(FirewallRule(macro: macro))) }
        try await make(.moveRule(0, to: 2))
        #expect(try await link.parts.firewall.firewall(of: .machine(machine)).rules.map(\.macro) == ["HTTPS", "SSH", "Ping"])
        #expect(try await link.parts.firewall.firewall(of: .machine(machine)).rules.map(\.id) == [0, 1, 2])
        await #expect(throws: ProxmoxError.rejected("Parameter verification failed.\nsource: no such ipset 'bureau'")) {
            try await make(.addRule(FirewallRule(source: "+bureau")))
        }
        try await make(.addSet(name: "bureau", comment: ""))
        try await make(.addRule(FirewallRule(source: "+bureau")))
        #expect(try await link.parts.firewall.firewall(of: .machine(machine)).rules.count == 4)
    }

    @Test func `a role that is given can be taken back`() async throws {
        let machine = try await machine(110)
        #expect(try await link.grants(on: machine).isEmpty)
        let holder = try #require(try await link.accessDirectory().holders.last)
        try await link.give("PVEVMUser", to: holder, on: machine)
        let grant = try #require(try await link.grants(on: machine).first)
        #expect(grant.isOwn(to: machine))
        try await link.revoke(grant)
        #expect(try await link.grants(on: machine).isEmpty)
        await #expect(throws: ProxmoxError.rejected("role 'Chef' does not exist")) { try await link.give("Chef", to: holder, on: machine) }
        // It can do everything already: Proxmox keeps nothing of it.
        try await link.give("PVEVMUser", to: .user("root@pam"), on: machine)
        #expect(try await link.grants(on: machine).isEmpty)
    }

    @Test func `the roles are those Proxmox 8 comes with`() throws {
        let roles = Dictionary(uniqueKeysWithValues: ProxmoxCatalog.roles.map { ($0.name, $0.privileges) })
        #expect(roles.count == 17)
        #expect(roles["NoAccess"] == [])
        #expect(roles["PVEVMUser"] == ["VM.Audit", "VM.Backup", "VM.Config.CDROM", "VM.Config.Cloudinit", "VM.Console", "VM.PowerMgmt"])
        let beyondAdmin = Set(try #require(roles["Administrator"])).subtracting(try #require(roles["PVEAdmin"]))
        #expect(beyondAdmin == [
            "Mapping.Modify", "Permissions.Modify", "Realm.Allocate", "Sys.AccessNetwork", "Sys.Incoming", "Sys.Modify", "Sys.PowerMgmt",
        ])
    }
}

/// Whatever is asked, sensible or not, and in whatever order: what is always true of a server stays true of the copy.
@Suite(.timeLimit(.minutes(1)))
struct RecordedLinkAtRandomTests {
    /// With a second place for disks: the server has only one.
    private let nas = Storage(
        id: "aris/nas", name: "nas", node: "aris", isShared: false, usage: Usage(used: 0, total: 1 << 40), accepts: [.virtualMachineDisk, .containerDisk, .backup, .installer]
    )

    private enum Request {
        case job(MachineJob, Machine)
        case edit(ConfigurationChange, Machine, digest: String)
        case create(MachineOrder)
        case fetch(SystemDownload, Storage)
        case delete(Volume.ID, Storage)
    }

    /// Between them, these two get through every kind of job.
    @Test(arguments: [31, 45] as [UInt64])
    func `nothing is lost, nor counted twice`(seed: UInt64) async throws {
        var dice = Dice(state: seed)
        let link = RecordedLink(pace: 0, with: [nas])
        for step in 1...200 {
            let before = await link.server
            let request = try await request(to: link, &dice)
            var isDone = true
            do {
                if let task = try await send(request, to: link) { isDone = try await link.outcome(of: task) == .succeeded }
            } catch {
                isDone = false
            }
            // A machine that starts once it is made does so in a task of its own.
            for task in await link.book.records where task.state == .running { _ = try await link.outcome(of: task.id) }
            let after = await link.server
            let faults = faults(of: after) + changes(from: before, to: after, wereAllowed: isDone)
            try #require(faults.isEmpty, "seed \(seed), step \(step), \(request)")
        }
    }

    /// Two at a time: giving one up must not touch what the other is doing.
    @Test(arguments: [7, 19] as [UInt64])
    func `what is interrupted might as well never have been asked`(seed: UInt64) async throws {
        var dice = Dice(state: seed)
        let link = RecordedLink(pace: 0, with: [nas])
        for step in 1...100 {
            // It goes on a little, so that there is more to interrupt.
            if let task = try? await send(request(to: link, &dice), to: link) { _ = try await link.outcome(of: task) }
            for task in await link.book.records where task.state == .running { _ = try await link.outcome(of: task.id) }

            let before = await link.server
            let slow = RecordedLink(pace: 3600, with: [nas])
            await slow.goOn(from: before)
            var (requests, tasks) = ([Request](), [TaskID]())
            while requests.count < 2 {
                let request = try await request(to: slow, &dice)
                // An edit is over at once when there is no disk to make.
                if case .edit = request { continue }
                requests.append(request)
                if let task = try? await send(request, to: slow) { tasks.append(task) }
            }
            for task in tasks.shuffled(using: &dice) { try await slow.interrupt(task) }
            let after = await slow.server
            let faults = faults(of: after) + changes(from: before, to: after, wereAllowed: false)
            try #require(faults.isEmpty, "seed \(seed), step \(step), \(requests)")
        }
    }

    /// - Returns: the task that does it. `nil` when it is done already.
    private func send(_ request: Request, to link: RecordedLink) async throws -> TaskID? {
        switch request {
        case .job(let job, let machine): try await link.launch(job, on: machine)
        case .edit(let change, let machine, let digest): try await link.apply(change, to: machine, digest: digest)
        case .create(let order): try await link.create(order)
        case .fetch(let download, let storage): try await link.fetch(download, to: storage)
        case .delete(let volume, let storage): try await link.delete(volume, from: storage)
        }
    }

    private func request(to link: RecordedLink, _ dice: inout Dice) async throws -> Request {
        let server = await link.server
        let machine = try #require(await link.snapshot().machines.randomElement(using: &dice))
        let copy = try #require(server.machines[machine.id])
        let storage = try #require(server.storages.all.randomElement(using: &dice))
        switch Int.random(in: 0...9, using: &dice) {
        case 0...3: return .job(job(on: copy, of: server, &dice), machine)
        case 4...6:
            var next = copy.configuration
            edit(&next, of: copy, &dice)
            return .edit(ConfigurationChange(from: copy.configuration, to: next), machine, digest: copy.digest)
        case 7: return .create(order(for: server, &dice))
        case 8:
            let template = TemplateCatalog.entries.randomElement(using: &dice)?.template.id ?? ""
            let address = ["https://releases.ubuntu.com/ubuntu-26.04.iso", "https://dl-cdn.alpinelinux.org/alpine-virt-3.23.iso", "https://ailleurs.fr/x.iso"].randomElement(using: &dice) ?? ""
            let installer = RemoteFile(address: try #require(URL(string: address)), name: String(address.split(separator: "/").last ?? ""), size: nil)
            return .fetch(Bool.random(using: &dice) ? .template(template) : .installer(installer), storage)
        default:
            // Its files alone: Proxmox deletes a disk that is still in use too, and leaves it to whoever asked to know.
            let files = server.storages.all.flatMap { server.storages.volumes(on: $0.name) }.filter { $0.machine == nil }.map(\.id).sorted()
            return .delete(files.randomElement(using: &dice) ?? "local:iso/aucun.iso", storage)
        }
    }

    private func order(for server: ServerCopy, _ dice: inout Dice) -> MachineOrder {
        let (id, startsAfter) = (Int.random(in: 99...114, using: &dice), Bool.random(using: &dice))
        let storage = ["local", "local-lvm", "local-lvm", "nas"].randomElement(using: &dice) ?? "nas"
        let files = server.storages.volumes(on: "local").sorted { $0.id < $1.id }
        if Bool.random(using: &dice) {
            let template = files.filter { $0.kind == .containerTemplate }.randomElement(using: &dice)?.id ?? "local:vztmpl/aucun.tar.zst"
            let size = [0.1, 1, 8].randomElement(using: &dice) ?? 8
            let options = ["hostname": "web", "net0": "name=eth0,bridge=vmbr0,ip=dhcp", "mp0": "nas:2,mp=/data", "rootfs": "\(storage):\(size)"]
            return MachineOrder(id: id, node: "aris", base: .container(template: template, access: RootAccess()), configuration: Configuration(options), startsAfter: startsAfter)
        }
        let drive = files.filter { $0.kind == .installer }.randomElement(using: &dice)?.id ?? "local:iso/aucun.iso"
        let options = [
            "cores": String(Int.random(in: 1...16, using: &dice)), "efidisk0": "local-lvm:1,efitype=4m,pre-enrolled-keys=1", "ide0": "local-lvm:cloudinit",
            "ide2": "\(drive),media=cdrom", "name": "essai", "net0": "virtio,bridge=vmbr0", "ostype": "win11", "scsi0": "\(storage):32", "tpmstate0": "nas:1,version=v2.0",
        ]
        return MachineOrder(id: id, node: "aris", base: .virtualMachine, configuration: Configuration(options), startsAfter: startsAfter)
    }

    private func faults(of server: ServerCopy) -> [String] {
        var faults: [String] = []
        var named: Set<Volume.ID> = []
        for machine in server.machines.values {
            if machine.hold != nil { faults.append("\(machine.id) is still held") }
            for snapshot in machine.snapshots.map(\.snapshot) {
                if let parent = snapshot.parent, !machine.snapshots.contains(where: { $0.snapshot.id == parent }) { faults.append("\(snapshot.id) comes from \(parent), which is gone") }
            }
            let present = machine.current == machine.configuration ? [machine.configuration] : [machine.current, machine.configuration]
            for (configuration, isKept) in present.map({ ($0, false) }) + machine.snapshots.map({ ($0.configuration, true) }) {
                let families = ["mp", "virtio", "scsi", "sata", "ide", "efidisk", "tpmstate", "unused"]
                let plugged = (["rootfs"] + families.flatMap(configuration.slots(of:))).compactMap(configuration.disk).filter { $0.storage != nil }
                // An installer belongs to nobody, and may go at any time.
                let disks = plugged.filter { !$0.volume.contains(":iso/") }
                for disk in plugged where disk.isPlanned { faults.append("\(machine.id) still asks for \(disk.volume)") }
                if Set(disks.map(\.volume)).count < disks.count { faults.append("\(machine.id) has the same disk twice") }
                for disk in disks {
                    named.insert(disk.volume)
                    guard let volume = server.storages[disk.volume] else {
                        // Proxmox makes this one again when it is needed.
                        if !(isKept && disk.isCloudInit) { faults.append("\(disk.volume) is gone, and \(machine.id) needs it") }
                        continue
                    }
                    if volume.machine != machine.id { faults.append("\(machine.id) has \(disk.volume)") }
                    if !isKept, let size = disk.size, size != volume.size { faults.append("\(disk.volume) is \(volume.size), not \(size)") }
                }
            }
            named.formUnion(machine.snapshots.compactMap(\.memory))
            if case .asleep(let memory) = machine.run?.state { named.insert(memory) }
        }
        for storage in server.storages.all {
            if let usage = storage.usage, !(0...usage.total).contains(usage.used) { faults.append("\(storage.name) holds \(usage.used)") }
            for volume in server.storages.volumes(on: storage.name) where [.virtualMachineDisk, .containerDisk].contains(volume.kind) && !named.contains(volume.id) {
                faults.append("nobody has \(volume.id)")
            }
        }
        return faults
    }

    /// The digest of a machine moves when something about it does, and nothing does when Proxmox has said no.
    private func changes(from old: ServerCopy, to new: ServerCopy, wereAllowed: Bool) -> [String] {
        func content(_ machine: MachineCopy) -> [Configuration] { [machine.current, machine.configuration] + machine.snapshots.map(\.configuration) }
        func volumes(_ server: ServerCopy) -> [Volume.ID: Int64] {
            Dictionary(uniqueKeysWithValues: server.storages.all.flatMap { server.storages.volumes(on: $0.name) }.map { ($0.id, $0.size) })
        }
        var faults: [String] = []
        for (id, machine) in new.machines {
            guard let before = old.machines[id] else { continue }
            let isSame = content(machine) == content(before) && machine.snapshots.map(\.snapshot) == before.snapshots.map(\.snapshot)
            if !isSame, machine.digest == before.digest { faults.append("the digest of \(id) is wrong") }
            if !wereAllowed, !isSame { faults.append("\(id) has changed all the same") }
        }
        if !wereAllowed, volumes(old) != volumes(new) || Set(old.machines.keys) != Set(new.machines.keys) { faults.append("something was made or lost all the same") }
        return faults
    }

    private func job(on machine: MachineCopy, of server: ServerCopy, _ dice: inout Dice) -> MachineJob {
        let slot = machine.configuration.disks.randomElement(using: &dice)?.id ?? "scsi0"
        let name = machine.snapshots.randomElement(using: &dice)?.snapshot.id ?? "aucun"
        let backups = server.storages.volumes(on: "nas").filter { $0.kind == .backup && $0.machine == machine.id }.map(\.id).sorted()
        let other = server.machines.keys.sorted().randomElement(using: &dice) ?? 109
        let storage = ["local", "local-lvm", "nas"].randomElement(using: &dice) ?? "nas"
        let isYes = Bool.random(using: &dice)
        let jobs: [MachineJob] = [
            .power(.start), .power(.stop), .power(.stop), .power(.shutdown), .power(.reboot), .power(.reset), .power(.pause), .power(.resume), .power(.hibernate),
            .takeSnapshot(name: "s\(Int.random(in: 1...6, using: &dice))", notes: "", keepsMemory: isYes), .restoreSnapshot(name), .deleteSnapshot(name),
            .backUp(BackupOptions(storage: "nas", mode: isYes ? .stop : .snapshot)),
            .restoreBackup(
                backups.randomElement(using: &dice) ?? "local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst",
                to: isYes ? .sameMachine : .newMachine(Int.random(in: 100...114, using: &dice), keepsAddresses: isYes)
            ),
            .growDisk(slot, to: Int64.random(in: 1...90, using: &dice) << 30), .moveDisk(slot, to: storage, deletesOriginal: isYes),
            .giveDisk(slot, to: other, slot: machine.kind == .container ? "mp5" : "scsi9"),
            .clone(CloneOptions(id: Int.random(in: 100...114, using: &dice), name: "copie", isFull: isYes, storage: isYes ? "nas" : nil, snapshot: machine.snapshots.isEmpty ? nil : name)),
            .convertToTemplate,
            // Now and then only, or there would soon be nobody left.
            server.machines.count > 5 ? .delete(forgets: isYes, destroysUnlistedDisks: false) : .power(.start),
        ]
        return jobs.randomElement(using: &dice) ?? .power(.start)
    }

    private func edit(_ next: inout Configuration, of machine: MachineCopy, _ dice: inout Dice) {
        let isContainer = machine.kind == .container
        let slot = "\(isContainer ? "mp" : ["scsi", "virtio", "sata", "ide"].randomElement(using: &dice) ?? "scsi")\(Int.random(in: 0...3, using: &dice))"
        let place = isContainer ? ",mp=/\(slot)" : ""
        switch Int.random(in: 0...8, using: &dice) {
        case 0: next[slot] = "nas:4\(place)"
        case 1: next[slot] = "local-lvm:4\(place)"
        case 2: if let disk = next.disks.randomElement(using: &dice) { next[disk.id] = nil }
        case 3: if let disk = next.disks.last, disk.use == .unused { next[slot] = disk.volume + place }
        case 4: next[.cores] = Int.random(in: 1...13, using: &dice)
        case 5: next[.memory] = Int64.random(in: 1...8, using: &dice) << 30
        case 6: next["net1"] = next["net1"] == nil ? isContainer ? "name=eth1,bridge=vmbr1" : "virtio,bridge=vmbr1" : nil
        case 7: next[isContainer ? "mp4" : "ide2"] = isContainer ? "/srv,mp=/srv" : "local-lvm:cloudinit"
        default: next[isContainer ? "features" : "efidisk0"] = isContainer ? "fuse=1" : "nas:1,efitype=4m"
        }
    }

    /// The same throws for the same seed.
    fileprivate struct Dice: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }
}

extension RecordedLink {
    /// Takes over from another copy.
    fileprivate func goOn(from server: ServerCopy) { self.server = server }
}

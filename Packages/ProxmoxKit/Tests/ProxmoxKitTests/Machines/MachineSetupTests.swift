import Testing
@testable import ProxmoxKit

struct MachineSetupTests {
    private func setup(_ kind: Machine.Kind, _ entries: String...) async throws -> MachineSetup {
        try await StubServer("GET /nodes/pve/\(kind.rawValue)/109/pending", .data("[\(entries.joined(separator: ","))]"))
            .client.setup(of: .sample(kind))
    }

    @Test func `a container as Proxmox answers it`() async throws {
        let setup = try await setup(
            .container,
            #"{"key":"cores","value":2}"#, #"{"key":"memory","value":4096}"#, #"{"key":"swap","value":"512"}"#, #"{"key":"arch","value":"amd64"}"#,
            #"{"key":"rootfs","value":"local-lvm:vm-109-disk-0,size=32G"}"#, #"{"key":"tags","value":"prive;web"}"#,
            #"{"key":"net0","value":"name=eth0,bridge=vmbr0,firewall=1,hwaddr=BC:24:11:6D:21:59,ip=dhcp,type=veth"}"#,
            #"{"key":"features","value":"nesting=1,keyctl=1"}"#, #"{"key":"unprivileged","value":1}"#, #"{"key":"onboot","value":1}"#,
            #"{"key":"ostype","value":"debian"}"#, #"{"key":"hostname","value":"web"}"#, #"{"key":"parent","value":"avant-maj"}"#,
            #"{"key":"description","value":"Site public\n"}"#, #"{"key":"digest","value":"b31c21c6557df3b345c310ffebf4dd2fc5741f24"}"#
        )
        #expect(setup.digest == "b31c21c6557df3b345c310ffebf4dd2fc5741f24")
        #expect(setup.next == setup.current)
        #expect(setup.waiting.isEmpty)

        let container = setup.current
        #expect(container["digest"] == nil)
        #expect((container[.name(of: .container)], container[.system], container[.notes]) == ("web", "debian", "Site public"))
        #expect((container[.cores], container[.memory], container[.swap]) == (2, 4_294_967_296, 536_870_912))
        #expect((container[.allowsNesting], container[.allowsKeyctl], container[.allowsFUSE], container[.isUnprivileged]) == (true, true, false, true))
        #expect(container[.tags] == ["prive", "web"])
        #expect(container.disks.map(\.id) == ["rootfs"])
        #expect(container.networkCards(in: .container).map(\.name) == ["eth0"])
    }

    @Test func `a virtual machine as Proxmox answers it`() async throws {
        let machine = try await setup(
            .virtualMachine,
            #"{"key":"cores","value":6}"#, #"{"key":"sockets","value":1}"#, #"{"key":"memory","value":"10240"}"#, #"{"key":"balloon","value":0}"#,
            #"{"key":"cpu","value":"host"}"#, #"{"key":"machine","value":"q35"}"#, #"{"key":"bios","value":"ovmf"}"#, #"{"key":"agent","value":"enabled=1"}"#,
            #"{"key":"vga","value":"serial0"}"#, #"{"key":"serial0","value":"socket"}"#, #"{"key":"scsihw","value":"virtio-scsi-single"}"#,
            #"{"key":"boot","value":"order=scsi0"}"#, #"{"key":"ipconfig0","value":"ip=dhcp"}"#, #"{"key":"ostype","value":"l26"}"#,
            #"{"key":"scsi0","value":"local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1"}"#, #"{"key":"ide2","value":"local-lvm:vm-110-cloudinit,media=cdrom"}"#,
            #"{"key":"efidisk0","value":"local-lvm:vm-110-disk-0,efitype=4m,pre-enrolled-keys=1,size=4M"}"#,
            #"{"key":"net0","value":"virtio=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1"}"#, #"{"key":"cicustom","value":"user=local:snippets/lab.yaml"}"#,
            #"{"key":"smbios1","value":"uuid=5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f"}"#, #"{"key":"meta","value":"creation-qemu=9.0.2,ctime=1788983075"}"#
        ).current
        #expect((machine[.cores], machine[.sockets], machine[.memory], machine[.minimumMemory]) == (6, 1, 10_737_418_240, 0))
        #expect((machine[.processorModel], machine[.chipset], machine[.firmware], machine[.display]) == ("host", "q35", "ovmf", "serial0"))
        #expect((machine[.usesGuestAgent], machine[.freezesForBackup], machine[.hasSecureBootKeys], machine[.discards("scsi0")]) == (true, true, true, true))
        #expect(machine[.bootDevices] == ["scsi0"])
        #expect(machine[.systemIdentity] == SystemIdentity(uuid: "5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f"))
        #expect(machine.disks.map(\.id) == ["scsi0", "ide2", "efidisk0"])
        #expect(machine.networkCards(in: .virtualMachine).map(\.assignedAddress) == ["dhcp"])
    }

    @Test func `a running machine keeps changes for its next start`() async throws {
        let setup = try await setup(
            .virtualMachine,
            #"{"key":"cores","value":6,"pending":8}"#, #"{"key":"memory","value":"10240","pending":"12288"}"#, #"{"key":"onboot","value":1,"delete":0}"#,
            #"{"key":"net1","value":"virtio=BC:24:11:4A:7E:BC,bridge=vmbr1","delete":1}"#, #"{"key":"net2","value":"virtio=BC:24:11:4A:7E:BD","delete":"2"}"#,
            #"{"key":"scsi1","pending":"local-lvm:vm-109-disk-2,size=8G"}"#, #"{"key":"cipassword","value":"**********","pending":"********** "}"#
        )
        #expect((setup.current[.cores], setup.next[.cores]) == (6, 8))
        #expect((setup.current[.memory], setup.next[.memory]) == (10_737_418_240, 12_884_901_888))
        #expect((setup.current.slots(of: "net"), setup.next.slots(of: "net")) == (["net1", "net2"], []))
        #expect((setup.current.disk("scsi1"), setup.next.disk("scsi1")?.size) == (nil, 8_589_934_592))
        #expect(setup.next[.startsAtBoot])
        #expect(setup.waiting == ["cipassword", "cores", "memory", "net1", "net2", "scsi1"])
    }

    @Test func `starting from no disk is not the same as saying nothing`() async throws {
        let disk = #"{"key":"ide0","value":"none,media=cdrom"}"#
        #expect(try await setup(.virtualMachine, disk, #"{"key":"boot","value":""}"#).current[.bootDevices] == [])
        #expect(try await setup(.virtualMachine, disk, #"{"key":"boot","value":" "}"#).current["boot"] == "")
        #expect(try await setup(.virtualMachine, disk).current[.bootDevices] == ["ide0"])
    }

    @Test func `a value that is no text is reported with its place`() async throws {
        await #expect(throws: ProxmoxError.unexpectedResponse("/nodes/pve/lxc/109/pending[1].value: expected text, found a list")) {
            try await setup(.container, #"{"key":"cores","value":2}"#, #"{"key":"lxc","value":[["lxc.apparmor.profile","unconfined"]]}"#)
        }
    }
}

struct ApplyTests {
    private static let upid = "UPID:pve:0029A489:0F29D5D6:6B308956:qmconfig:110:root@pam!trame:"

    /// Sends what differs, and returns what Proxmox received.
    private func sent(
        to kind: Machine.Kind, from old: [String: String], pending: String = "[]", _ edit: (inout Configuration) -> Void
    ) async throws -> [StubServer.Request] {
        let root = "/nodes/pve/\(kind.rawValue)/109"
        let server = try StubServer([
            "GET \(root)/pending": [.data(pending)], "\(kind == .container ? "PUT" : "POST") \(root)/config": [.data("null")],
        ])
        let old = Configuration(old)
        var new = old
        edit(&new)
        let task = try await server.client.apply(ConfigurationChange(from: old, to: new), to: .sample(kind), digest: "b31c")
        #expect(task == nil)
        return server.requests
    }

    @Test func `a container`() async throws {
        let requests = try await sent(to: .container, from: ["cores": "2", "swap": "512"]) {
            $0[.cores] = 4
            $0[.name(of: .container)] = "web"
        }
        #expect(requests.map(\.line) == ["PUT /nodes/pve/lxc/109/config"])
        #expect(requests.map(\.body) == ["cores=4&hostname=web&digest=b31c"])
    }

    /// Proxmox answers "you can't use '-delete features' and '-revert features' at the same time", and `delete` alone lets the waiting value come back.
    @Test func `what a container forgets is deleted, reverted, or both in turn`() async throws {
        let pending = #"""
        [{"key":"onboot","value":1},{"key":"nameserver","value":"1.1.1.1"},{"key":"mp0","pending":"nas:8,mp=/srv"},{"key":"tty","value":4,"pending":6}]
        """#
        let next = ["onboot": "1", "nameserver": "1.1.1.1", "mp0": "nas:8,mp=/srv", "tty": "6"]
        let plain = try await sent(to: .container, from: next, pending: pending) {
            $0[.startsAtBoot] = false
            $0[.nameserver] = ""
            $0[.cores] = 4
        }
        #expect(plain.map(\.line) == ["GET /nodes/pve/lxc/109/pending", "PUT /nodes/pve/lxc/109/config"])
        #expect(plain.last?.body == "cores=4&digest=b31c&delete=nameserver%2Conboot")

        let waiting = try await sent(to: .container, from: next, pending: pending) {
            $0["mp0"] = nil
            $0[.startsAtBoot] = false
        }
        #expect(waiting.dropFirst().map(\.body) == ["digest=b31c&revert=mp0&delete=onboot"])

        // Its new value waits for a restart, and now it should have none.
        let replaced = try await sent(to: .container, from: next, pending: pending) {
            $0[.terminalCount] = 2
            $0["mp0"] = nil
        }
        #expect(replaced.dropFirst().map(\.body) == ["revert=tty&digest=b31c", "revert=mp0&delete=tty"])
    }

    /// There, `delete` also takes out what waits.
    @Test func `a virtual machine`() async throws {
        let requests = try await sent(to: .virtualMachine, from: ["scsi1": "local-lvm:vm-109-disk-2,size=8G", "onboot": "1"]) {
            $0["scsi1"] = nil
            $0[.startsAtBoot] = false
            $0[.usesGuestAgent] = true
        }
        #expect(requests.map(\.line) == ["POST /nodes/pve/qemu/109/config"])
        #expect(requests.map(\.body) == ["agent=1&delete=onboot%2Cscsi1&digest=b31c&background_delay=3"])
    }

    @Test func `what takes time is a job to follow`() async throws {
        let server = try StubServer("POST /nodes/pve/qemu/110/config", .data(#""\#(Self.upid)""#))
        let change = ConfigurationChange(from: Configuration(), to: Configuration(["scsi1": "local-lvm:32"]))
        let task = try await server.client.apply(change, to: .sample(.virtualMachine, id: 110), digest: "e403")
        #expect(task?.rawValue == Self.upid)
        #expect(server.requests.map(\.body) == ["scsi1=local-lvm%3A32&digest=e403&background_delay=3"])
    }

    @Test func `keys are escaped twice, once for the option and once for the form`() async throws {
        let requests = try await sent(to: .virtualMachine, from: [:]) { $0[.cloudInitKeys] = "ssh-ed25519 AA+A" }
        #expect(requests.map(\.body) == ["sshkeys=ssh-ed25519%2520AA%252BA&digest=b31c&background_delay=3"])
    }

    @Test func `a machine can be told to start from nothing`() async throws {
        let requests = try await sent(to: .virtualMachine, from: ["boot": "order=scsi0", "scsi0": "local-lvm:vm-109-disk-1"]) { $0[.bootDevices] = [] }
        #expect(requests.map(\.body) == ["boot=&digest=b31c&background_delay=3"])
    }

    @Test func `a change that waits for a restart is taken back`() async throws {
        let current = Configuration(["cores": "6", "cipassword": "**********"])
        let next = ["cores": "8", "cipassword": "********** ", "net1": "virtio,bridge=vmbr1"]
        let requests = try await sent(to: .virtualMachine, from: next) { draft in
            for option in ConfigurationChange(from: current, to: draft).options { draft[option] = current[option] }
        }
        // The stars are not a password: Proxmox alone knows the one to put back.
        #expect(requests.map(\.body) == ["cores=6&delete=net1&digest=b31c&revert=cipassword&background_delay=3"])
    }

    @Test func `a new password is sent, and the stars never are`() async throws {
        let requests = try await sent(to: .virtualMachine, from: ["cipassword": "**********", "ciuser": "lab"]) {
            $0[.cloudInitPassword] = "p+ss"
            $0[.cloudInitUser] = "moi"
        }
        #expect(requests.map(\.body) == ["cipassword=p%2Bss&ciuser=moi&digest=b31c&background_delay=3"])
    }

    @Test func `nothing is asked when nothing has changed`() async throws {
        #expect(try await sent(to: .container, from: ["cores": "2"]) { _ in }.isEmpty)
    }

    @Test func `somebody else changed the machine in between`() async throws {
        let message = "detected modified configuration - file changed by other user? Try again."
        let server = try StubServer("PUT /nodes/pve/lxc/109/config", .refusal(status: 500, message: message))
        await #expect(throws: ProxmoxError.rejected(message)) {
            try await server.client.apply(ConfigurationChange(from: Configuration(), to: Configuration(["cores": "2"])), to: .sample(.container), digest: "old")
        }
    }
}

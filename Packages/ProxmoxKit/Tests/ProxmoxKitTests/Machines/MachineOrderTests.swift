import Testing
@testable import ProxmoxKit

struct MachineOrderTests {
    private static let task = "UPID:pve:0029A489:0F29D5D6:6B308956:vzcreate:111:root@pam!trame:"
    private static let debian = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
    private static let nobody = MachineOrder.Base.container(template: debian, access: RootAccess())

    /// Asks for it and returns what Proxmox received.
    private func body(_ base: MachineOrder.Base, startsAfter: Bool = false, _ options: [String: String]) async throws -> String {
        let order = MachineOrder(id: 111, node: "pve", base: base, configuration: Configuration(options), startsAfter: startsAfter)
        let line = "POST /nodes/pve/\(order.kind.rawValue)"
        let server = try StubServer(line, .data(#""\#(Self.task)""#))
        #expect(try await server.client.create(order).rawValue == Self.task)
        #expect(server.requests.map(\.line) == [line])
        return try #require(server.requests.first).body
    }

    /// The same, by name and once Proxmox has read it.
    private func fields(_ base: MachineOrder.Base, _ options: [String: String]) async throws -> [String: String] {
        let pairs = try await body(base, options).split(separator: "&").map { $0.split(separator: "=", omittingEmptySubsequences: false).map(String.init) }
        return Dictionary(uniqueKeysWithValues: pairs.map { ($0[0], $0[1].removingPercentEncoding ?? "") })
    }

    @Test func `a container, with everything it will have`() async throws {
        let body = try await body(.container(template: Self.debian, access: RootAccess(password: "correct horse")), startsAfter: true, [
            "hostname": "web", "unprivileged": "1", "features": "nesting=1", "cores": "2", "memory": "1024", "rootfs": "local-lvm:8", "cmode": "shell",
            "net0": "name=eth0,bridge=vmbr0,firewall=1,ip=dhcp",
        ])
        #expect(body == "cmode=shell&cores=2&features=nesting%3D1&hostname=web&memory=1024&net0=name%3Deth0%2Cbridge%3Dvmbr0%2Cfirewall%3D1%2Cip%3Ddhcp"
            + "&rootfs=local-lvm%3A8&vmid=111&start=1&ostemplate=local%3Avztmpl%2Fdebian-13-standard_13.6-1_amd64.tar.zst&unprivileged=1&password=correct%20horse")
    }

    @Test func `a virtual machine, with its installer in a drive`() async throws {
        let body = try await body(.virtualMachine, [
            "name": "lab", "ostype": "win11", "machine": "q35", "bios": "ovmf", "efidisk0": "local-lvm:1,efitype=4m,pre-enrolled-keys=1",
            "ide2": "local:iso/win11.iso,media=cdrom", "scsi0": "local-lvm:64,iothread=1", "boot": "order=scsi0;ide2",
        ])
        #expect(body == "bios=ovmf&boot=order%3Dscsi0%3Bide2&efidisk0=local-lvm%3A1%2Cefitype%3D4m%2Cpre-enrolled-keys%3D1&ide2=local%3Aiso%2Fwin11.iso%2Cmedia%3Dcdrom"
            + "&machine=q35&name=lab&ostype=win11&scsi0=local-lvm%3A64%2Ciothread%3D1&vmid=111")
    }

    /// Up to version 8 a container that does not say is privileged, from version 9 on it is not.
    @Test func `a container says whether it is privileged`() async throws {
        #expect(try await fields(Self.nobody, ["rootfs": "local-lvm:8", "unprivileged": "1"])["unprivileged"] == "1")
        #expect(try await fields(Self.nobody, ["rootfs": "local-lvm:8"])["unprivileged"] == "0")
        #expect(try await fields(.virtualMachine, ["name": "lab"])["unprivileged"] == nil)
    }

    @Test func `what was typed arrives as it was typed`() async throws {
        var configuration = Configuration()
        configuration[.notes] = "# Site\n\nà 100 % + tests & co"
        let keys = ["ssh-ed25519 AAAAC3Nz+/a= moi@mac", "ssh-rsa AAAAB3Nz+/b== bureau"]
        let sent = try await fields(.container(template: Self.debian, access: RootAccess(password: "é+&=%2B 5", keys: keys)), configuration.options)
        #expect(sent["description"] == "# Site\n\nà 100 % + tests & co\n")
        #expect(sent["password"] == "é+&=%2B 5")
        #expect(sent["ssh-public-keys"] == "ssh-ed25519 AAAAC3Nz+/a= moi@mac\nssh-rsa AAAAB3Nz+/b== bureau")
    }

    @Test func `nobody enters without a password or a key`() async throws {
        for access in [RootAccess(), RootAccess(password: "", keys: [])] {
            let sent = try await fields(.container(template: Self.debian, access: access), ["rootfs": "local-lvm:8"])
            #expect(sent.keys.sorted() == ["ostemplate", "rootfs", "unprivileged", "vmid"])
        }
    }

    @Test func `what makes no sense for a new machine is left out`() async throws {
        let sent = try await fields(.virtualMachine, [
            "net0": "virtio,bridge=vmbr0", "ipconfig0": "gw=192.168.1.1", "scsi0": "local-lvm:0.5,import-from=,ssd=1", "boot": "order=scsi0;scsi1;net0",
            "digest": "b31c", "lock": "create", "unused0": "local-lvm:vm-111-disk-0",
        ])
        #expect(sent == ["vmid": "111", "net0": "virtio,bridge=vmbr0", "scsi0": "local-lvm:0.5,ssd=1", "boot": "order=scsi0;net0"])
    }

    /// Proxmox would write it down as it is, where ` #` ends what cloud-init reads.
    @Test func `the password of cloud-init is encrypted, except for Windows`() async throws {
        let linux = try #require(try await fields(.virtualMachine, ["ostype": "l26", "cipassword": "été #1"])["cipassword"])
        let salt = try #require(linux.wholeMatch(of: /\$6\$([.\/0-9A-Za-z]{16})\$[.\/0-9A-Za-z]{86}/)).1
        #expect(linux == EncryptedPassword("été #1", salt: String(salt)).text)
        #expect(try await fields(.virtualMachine, ["ostype": "win11", "cipassword": "été #1"])["cipassword"] == "été #1")
        #expect(try await fields(.virtualMachine, ["cipassword": "$5$salt$hash"])["cipassword"] == "$5$salt$hash")
    }

    @Test func `a number that is taken`() async throws {
        let server = try StubServer("POST /nodes/pve/lxc", .refusal(status: 500, message: #"CT 111 already exists on node 'pve'\n"#))
        let order = MachineOrder(id: 111, node: "pve", base: Self.nobody, configuration: Configuration(), startsAfter: false)
        await #expect(throws: ProxmoxError.rejected("CT 111 already exists on node 'pve'")) { try await server.client.create(order) }
    }

    @Test func `the password of root never shows`() {
        let access = RootAccess(password: "correct horse")
        let order = MachineOrder(id: 111, node: "pve", base: .container(template: Self.debian, access: access), configuration: Configuration(), startsAfter: true)
        for value in [access, order] as [Any] {
            var dumped = ""
            dump(value, to: &dumped)
            #expect(!"\(value) \(String(reflecting: value)) \(dumped)".contains("correct"))
        }
    }
}

struct EncryptedPasswordTests {
    /// Made with `openssl passwd -6`.
    @Test(arguments: [
        ("Hello world!", "saltstring", "svn8UoSVapNtMuq1ukKS4tPQd8iKwSMHWjl/O817G3uBnIFNjnQJuesI68u4OTLiBFdcbYEdFCoEOfaS35inz1"),
        ("été #1: 100 %", "k8Zr.w/Q2mXa", "deeVfVrvdzShgrbOCSLZGZct5BMjM3fhr4lPmVyYMXZkNYcJpc6tWjW36YA9WfvWSwGlX.7Cjz9GvORyUowXH1"),
        ("a very long sentence that somebody has chosen as a password, well over sixty-four bytes", "abcdefghijklmnop",
         "N.Ch7eMUTINCXE0GKRmAeUrda19RKOJRwGTwFWFq7woVRoU4g596ME/NB6TU.QWUX4l6bsGieJgxD.BGlqrlG0"),
        ("a", "x", "6Zqbz8j5rMHIeJ1ujjjFXuZXSa/VORj.fVUEQcJc.rjR9.wCKlhZuymRQLtIEzcxNmqwX/fRNvM45BbvFayY51"),
    ])
    func `Linux finds the same`(password: String, salt: String, result: String) {
        #expect(EncryptedPassword(password, salt: salt).text == "$6$\(salt)$\(result)")
    }
}

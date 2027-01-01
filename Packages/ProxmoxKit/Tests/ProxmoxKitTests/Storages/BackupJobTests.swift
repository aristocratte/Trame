import Testing
@testable import ProxmoxKit

struct BackupJobTests {
    /// Proxmox removes them by default, following the storage's retention rules.
    @Test func `a backup never removes older ones`() async throws {
        #expect(try await MachineJob.backUp(BackupOptions(storage: "local", mode: .suspend)).sent(on: .container, to: "POST /nodes/pve/vzdump").body
            == "vmid=109&storage=local&mode=suspend&compress=zstd&remove=0")
    }

    @Test func `a backup to keep, uncompressed`() async throws {
        let options = BackupOptions(storage: "nas", mode: .stop, compression: .none, notes: "Avant Debian 13", isProtected: true)
        #expect(try await MachineJob.backUp(options).sent(on: .virtualMachine, to: "POST /nodes/pve/vzdump").body
            == "vmid=109&storage=nas&mode=stop&compress=0&remove=0&notes-template=Avant%20Debian%2013&protected=1")
    }

    /// Proxmox refuses a line break, reads `\n` as one, and replaces `{{vmid}}`.
    @Test(arguments: [
        ("Avant\nla mise à jour\n", #"Avant\nla mise à jour\n"#),
        ("Collé de\r\nWindows", #"Collé de\nWindows"#),
        (#"C:\new"#, #"C:\\new"#),
        ("{{vmid}} et {{autre}}", "{\u{2060}{vmid}} et {\u{2060}{autre}}"),
        ("{{{node}}}", "{{\u{2060}{node}}}"),
        ("{ {node} } {{ }} {{", "{ {node} } {{ }} {{"),
    ])
    func `notes come out as they were typed`(typed: String, sent: String) async throws {
        let job = MachineJob.backUp(BackupOptions(storage: "local", notes: typed))
        let body = try await job.sent(on: .container, to: "POST /nodes/pve/vzdump").body
        #expect(body.hasSuffix("&notes-template=\(sent.percentEncoded)"))
    }

    private static let backup = "local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst"
    private static let configuration = "GET /nodes/pve/vzdump/extractconfig"

    @Test func `Proxmox puts the disks of a virtual machine back by itself`() async throws {
        #expect(try await MachineJob.restoreBackup("nas:backup/a.vma.zst", to: .sameMachine).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu").body
            == "vmid=109&archive=nas%3Abackup%2Fa.vma.zst&force=1")
    }

    @Test(arguments: [(false, "&unique=1"), (true, "")])
    func `beside the machine, a backup never overwrites anything, and gets new hardware addresses unless it keeps them`(keepsAddresses: Bool, ending: String) async throws {
        let job = MachineJob.restoreBackup("nas:backup/a.vma.zst", to: .newMachine(111, keepsAddresses: keepsAddresses))
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu").body == "vmid=111&archive=nas%3Abackup%2Fa.vma.zst\(ending)")
        #expect(job.busyMachine(on: 109) == 111)
    }

    /// Without a storage, Proxmox would try `local`, which rarely takes them.
    @Test func `a container goes back to the storage it was on`() async throws {
        let saved = #"#Site public\nhostname: web\nrootfs: local-lvm:vm-109-disk-0,size=32G\nmp0: local-lvm:vm-109-disk-1,mp=/srv,size=8G\nunused0: nas:vm-109-disk-7\n"#
        for (target, ending) in [(RestoreTarget.sameMachine, "&force=1"), (.newMachine(111, keepsAddresses: false), "&unique=1")] {
            let job = MachineJob.restoreBackup(Self.backup, to: target)
            let request = try await job.sent(on: .container, to: "POST /nodes/pve/lxc", after: [Self.configuration: [.data("\"\(saved)\"")]])
            #expect(request.body == "vmid=\(job.busyMachine(on: 109))&ostemplate=\(Self.backup.percentEncoded)&restore=1\(ending)&storage=local-lvm")
        }
    }

    @Test func `volumes from several storages each go back to theirs`() async throws {
        let saved = #"mp0: nas:109/vm-109-disk-1.raw,mp=/srv,backup=1,size=1536M\nmp3: /mnt/photos,mp=/photos\nrootfs: volume=local-lvm:vm-109-disk-0,size=32G\n\n[avant-maj]\nrootfs: old:vm-109-disk-0,size=4G\n"#
        let request = try await MachineJob.restoreBackup(Self.backup, to: .sameMachine).sent(on: .container, to: "POST /nodes/pve/lxc", after: [Self.configuration: [.data("\"\(saved)\"")]])
        #expect(request.body == "vmid=109&ostemplate=\(Self.backup.percentEncoded)&restore=1&force=1"
            + "&rootfs=\("local-lvm:32.0".percentEncoded)&mp0=\("nas:1.5,mp=/srv,backup=1".percentEncoded)&mp3=\("/mnt/photos,mp=/photos".percentEncoded)")
    }

    @Test func `nothing is destroyed when a volume cannot be made again`() async throws {
        let server = try StubServer(Self.configuration, .data(#""rootfs: local-lvm:vm-109-disk-0,size=32G\nmp0: nas:vm-109-disk-1,mp=/srv\n""#))
        await #expect(throws: ProxmoxError.unexpectedResponse("the backup does not say how large mp0 is")) {
            try await server.client.launch(.restoreBackup(Self.backup, to: .sameMachine), on: .sample(.container))
        }
        #expect(server.requests.count == 1)
    }
}

import Testing
@testable import ProxmoxKit

struct JobOptionsTests {
    @Test func `a shutdown can be given its own delay, and what happens after it`() async throws {
        #expect(try await MachineJob.shutDown(ShutdownTerms(delay: 180)).sent(on: .container, to: "POST /nodes/pve/lxc/109/status/shutdown").body == "timeout=180")
        #expect(try await MachineJob.shutDown(ShutdownTerms(delay: 30, cutsPower: true)).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/status/shutdown").body
            == "timeout=30&forceStop=1")
        #expect(try await MachineJob.shutDown(ShutdownTerms()).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/status/shutdown").body == "")
    }

    @Test func `the disk of a virtual machine changes format, on another storage or where it is`() async throws {
        let job = MachineJob.convertDisk("scsi0", to: .qcow2, on: "nas", deletesOriginal: true)
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/move_disk").body == "disk=scsi0&storage=nas&delete=1&format=qcow2")

        let server = try StubServer([:])
        await #expect(throws: ProxmoxError.rejected("Only a virtual machine can do that.")) { try await server.client.launch(job, on: .sample(.container)) }
        #expect(server.requests.isEmpty)
    }

    @Test(arguments: [
        ("nas:110/vm-110-disk-0.qcow2", DiskFormat.qcow2), ("nas:110/vm-110-disk-0.raw", .raw), ("local-lvm:vm-110-disk-0", nil), ("/srv/disque.qcow2", nil),
    ] as [(String, DiskFormat?)])
    func `a disk that is a file says how it is written`(volume: String, format: DiskFormat?) {
        #expect(Disk(id: "scsi0", volume: volume, size: nil, use: .data).format == format)
    }

    @Test func `a clone goes where it is told, as it is told`() async throws {
        var options = CloneOptions(id: 111, name: "lab", storage: "nas")
        (options.node, options.format, options.pool, options.bandwidth) = ("pve2", .qcow2, "lab/web", 51_200)
        #expect(try await MachineJob.clone(options).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/clone").body
            == "newid=111&full=1&name=lab&storage=nas&target=pve2&format=qcow2&pool=lab%2Fweb&bwlimit=51200")
        // Its volumes are not files, whatever the storage.
        #expect(try await MachineJob.clone(options).sent(on: .container, to: "POST /nodes/pve/lxc/109/clone").body
            == "newid=111&full=1&hostname=lab&storage=nas&target=pve2&pool=lab%2Fweb&bwlimit=51200")
        // Nothing is copied: there is nothing to write in a format, nor to slow down.
        options.isFull = false
        #expect(try await MachineJob.clone(options).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/clone").body
            == "newid=111&full=0&name=lab&target=pve2&pool=lab%2Fweb")
    }

    @Test func `a virtual machine comes back with other settings than those of its backup`() async throws {
        var changes = RestoreChanges()
        (changes.storage, changes.name, changes.cores, changes.sockets, changes.memory) = ("nas", "lab", 2, 1, 4 << 30)
        (changes.pool, changes.bandwidth, changes.startsMeanwhile) = ("lab", 0, true)
        let job = MachineJob.restoreChanged("pbs:backup/vm/109/2026-12-28T03:00:00Z", to: .newMachine(111, keepsAddresses: false), changes)
        #expect(job.busyMachine(on: 109) == 111)
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu").body
            == "vmid=111&archive=pbs%3Abackup%2Fvm%2F109%2F2026-12-28T03%3A00%3A00Z&unique=1&storage=nas&name=lab&cores=2&memory=4096&sockets=1&live-restore=1&pool=lab&bwlimit=0")
    }

    /// Nobody has to look into the backup then: Proxmox makes every volume on the storage it is given.
    @Test func `the volumes of a container all go to the storage that was chosen`() async throws {
        var changes = RestoreChanges()
        (changes.storage, changes.name, changes.isUnprivileged) = ("nas", "lab", true)
        let job = MachineJob.restoreChanged("local:backup/a.tar.zst", to: .sameMachine, changes)
        #expect(job.busyMachine(on: 109) == 109)
        #expect(try await job.sent(on: .container, to: "POST /nodes/pve/lxc").body
            == "vmid=109&ostemplate=local%3Abackup%2Fa.tar.zst&restore=1&force=1&storage=nas&hostname=lab&unprivileged=1")
    }

    @Test func `the volumes of a container go back where they were when only its settings change`() async throws {
        var changes = RestoreChanges()
        changes.memory = 1 << 30
        let held = StubServer.Reply.data(#""rootfs: local-lvm:vm-109-disk-0,size=8G\nmp0: nas:109/vm-109-disk-1.raw,mp=/srv,size=2G\n""#)
        let sent = try await MachineJob.restoreChanged("local:backup/a.tar.zst", to: .newMachine(111, keepsAddresses: true), changes)
            .sent(on: .container, to: "POST /nodes/pve/lxc", after: ["GET /nodes/pve/vzdump/extractconfig": [held]])
        #expect(sent.body == "vmid=111&ostemplate=local%3Abackup%2Fa.tar.zst&restore=1&memory=1024&rootfs=local-lvm%3A8.0&mp0=nas%3A2.0%2Cmp%3D%2Fsrv")
    }
}

import Testing
@testable import ProxmoxKit

extension MachineJob {
    static let sampleTask = "UPID:pve:0029A489:0F29D5D6:6B308956:vzjob:109:root@pam!trame:"

    /// Launches it and returns what Proxmox received last. Other answers can be prepared for what comes before.
    func sent(on kind: Machine.Kind, to line: String, after answers: [String: [StubServer.Reply]] = [:]) async throws -> StubServer.Request {
        let server = try StubServer(answers.merging([line: [.data("\"\(Self.sampleTask)\"")]]) { answer, _ in answer })
        let task = try await server.client.launch(self, on: .sample(kind))
        #expect(task.rawValue == Self.sampleTask)
        #expect(task.node == "pve")
        return try #require(server.requests.last)
    }
}

struct MachineJobTests {
    @Test(arguments: [(PowerAction.start, "start", ""), (.shutdown, "shutdown", ""), (.reboot, "reboot", ""), (.stop, "stop", "overrule-shutdown=1")])
    func `power, for both kinds of machines`(action: PowerAction, command: String, body: String) async throws {
        #expect(try await MachineJob.power(action).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/status/\(command)").body == body)
        #expect(try await MachineJob.power(action).sent(on: .container, to: "POST /nodes/pve/lxc/109/status/\(command)").body == body)
    }

    /// Proxmox would dump the processes of a container and turn it off.
    @Test(arguments: [(PowerAction.reset, "reset", ""), (.pause, "suspend", ""), (.resume, "resume", ""), (.hibernate, "suspend", "todisk=1")])
    func `what only a virtual machine does is never sent for a container`(action: PowerAction, command: String, body: String) async throws {
        #expect(try await MachineJob.power(action).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/status/\(command)").body == body)

        let server = try StubServer([:])
        await #expect(throws: ProxmoxError.rejected("Only a virtual machine can do that.")) {
            try await server.client.launch(.power(action), on: .sample(.container))
        }
        #expect(server.requests.isEmpty)
    }

    @Test func `under high availability, its manager cuts the power its own way`() async throws {
        let refusal = StubServer.Reply.refusal(
            status: 400, message: #"Parameter verification failed.\n"#, errors: #"{"overrule-shutdown":"Not applicable for HA resources."}"#
        )
        let server = try StubServer(["POST /nodes/pve/qemu/109/status/stop": [refusal, .data("\"\(MachineJob.sampleTask)\"")]])
        #expect(try await server.client.launch(.power(.stop), on: .sample(.virtualMachine)).rawValue == MachineJob.sampleTask)
        #expect(server.requests.map(\.body) == ["overrule-shutdown=1", ""])
    }

    @Test func `before version 8.2, a shutdown that hangs is ended by hand`() async throws {
        let refusal = StubServer.Reply.refusal(
            status: 400, message: #"Parameter verification failed.\n"#,
            errors: #"{"overrule-shutdown":"property is not defined in schema and the schema does not allow additional properties"}"#
        )
        let hanging = "UPID:pve:0029A490:0F29D5D7:6B308957:vzshutdown:109:root@pam!trame:"
        let server = try StubServer([
            "POST /nodes/pve/lxc/109/status/stop": [refusal, .data("\"\(MachineJob.sampleTask)\"")],
            "GET /nodes/pve/tasks": [.data(#"""
            [{"upid":"\#(hanging)","type":"vzshutdown","id":"109","user":"root@pam","starttime":1798342999,"status":"RUNNING"},
             {"upid":"UPID:pve:0029A491:0F29D5D8:6B308958:vncproxy:109:root@pam:","type":"vncproxy","id":"109","user":"root@pam","starttime":1798343000,"status":"RUNNING"},
             {"upid":"UPID:pve:0029A488:0F29D5D6:6B308000:vzshutdown:109:root@pam:","type":"vzshutdown","id":"109","user":"root@pam","starttime":1798340608,
              "endtime":1798340610,"status":"OK"}]
            """#)],
            "DELETE /nodes/pve/tasks/\(hanging)": [.data("null")],
        ])
        #expect(try await server.client.launch(.power(.stop), on: .sample(.container)).rawValue == MachineJob.sampleTask)
        #expect(server.requests.map(\.line) == [
            "POST /nodes/pve/lxc/109/status/stop", "GET /nodes/pve/tasks", "DELETE /nodes/pve/tasks/\(hanging.percentEncoded)", "POST /nodes/pve/lxc/109/status/stop",
        ])
        #expect(server.requests.last?.body == "")
    }

    @Test func `any other refusal to cut the power stands`() async throws {
        let server = try StubServer("POST /nodes/pve/lxc/109/status/stop", .refusal(status: 403, message: "Permission check failed (/vms/109, VM.PowerMgmt)"))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed (/vms/109, VM.PowerMgmt)")) {
            try await server.client.launch(.power(.stop), on: .sample(.container))
        }
        #expect(server.requests.count == 1)
    }

    @Test func `only a virtual machine can keep its memory in a snapshot`() async throws {
        let job = MachineJob.takeSnapshot(name: "avant-maj", notes: "Noyau 6.8", keepsMemory: true)
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/snapshot").body == "snapname=avant-maj&description=Noyau%206.8&vmstate=1")
        #expect(try await job.sent(on: .container, to: "POST /nodes/pve/lxc/109/snapshot").body == "snapname=avant-maj&description=Noyau%206.8")
    }

    @Test func `going back to a snapshot, and dropping one`() async throws {
        #expect(try await MachineJob.restoreSnapshot("avant-maj").sent(on: .container, to: "POST /nodes/pve/lxc/109/snapshot/avant-maj/rollback").body == "")
        #expect(try await MachineJob.deleteSnapshot("avant-maj").sent(on: .container, to: "DELETE /nodes/pve/lxc/109/snapshot/avant-maj").query == nil)
    }

    @Test func `a disk grows to a size, not by a size`() async throws {
        #expect(try await MachineJob.growDisk("rootfs", to: 42_949_672_960).sent(on: .container, to: "PUT /nodes/pve/lxc/109/resize").body
            == "disk=rootfs&size=42949672960")
    }

    @Test func `a disk moves to another storage, or to another machine`() async throws {
        #expect(try await MachineJob.moveDisk("scsi0", to: "nas", deletesOriginal: true).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/move_disk").body
            == "disk=scsi0&storage=nas&delete=1")
        #expect(try await MachineJob.moveDisk("rootfs", to: "nas", deletesOriginal: false).sent(on: .container, to: "POST /nodes/pve/lxc/109/move_volume").body
            == "volume=rootfs&storage=nas")
        #expect(try await MachineJob.giveDisk("scsi1", to: 111, slot: "scsi0").sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/move_disk").body
            == "disk=scsi1&target-vmid=111&target-disk=scsi0")
        #expect(try await MachineJob.giveDisk("mp0", to: 111, slot: "mp1").sent(on: .container, to: "POST /nodes/pve/lxc/109/move_volume").body
            == "volume=mp0&target-vmid=111&target-volume=mp1")
    }

    @Test func `a clone has a name, or a host name`() async throws {
        let options = CloneOptions(id: 111, name: "lab", storage: "nas", snapshot: "avant-maj")
        #expect(try await MachineJob.clone(options).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/clone").body
            == "newid=111&full=1&name=lab&storage=nas&snapname=avant-maj")
        #expect(try await MachineJob.clone(CloneOptions(id: 111, name: "lab")).sent(on: .container, to: "POST /nodes/pve/lxc/109/clone").body == "newid=111&full=1&hostname=lab")
    }

    /// Proxmox refuses a storage for a clone that copies nothing.
    @Test func `a linked clone stays on the storage of its template`() async throws {
        let options = CloneOptions(id: 111, name: "", isFull: false, storage: "nas")
        #expect(try await MachineJob.clone(options).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/clone").body == "newid=111&full=0")
    }

    @Test func `a virtual machine becomes a template`() async throws {
        #expect(try await MachineJob.convertToTemplate.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/template").body == "")
    }

    @Test func `the task that makes a template of a container is looked up`() async throws {
        func entry(_ kind: String, _ start: String) -> String {
            #"{"upid":"UPID:pve:0029A489:0F29D5D6:\#(start):\#(kind):109:root@pam!trame:","type":"\#(kind)","id":"109","user":"root@pam","starttime":\#(Int(start, radix: 16)!)}"#
        }
        let server = try StubServer([
            "POST /nodes/pve/lxc/109/template": [.data("null")],
            "GET /nodes/pve/tasks": [.data("[\(entry("vztemplate", "6B308000")),\(entry("vztemplate", "6B308956")),\(entry("vncproxy", "6B308999"))]"), .data("[]")],
        ])
        let container = Machine.sample(.container)
        #expect(try await server.client.launch(.convertToTemplate, on: container).rawValue == "UPID:pve:0029A489:0F29D5D6:6B308956:vztemplate:109:root@pam!trame:")
        await #expect(throws: ProxmoxError.unexpectedResponse("/nodes/pve/lxc/109/template: no task was started")) {
            try await server.client.launch(.convertToTemplate, on: container)
        }
    }

    @Test func `a container is stopped to change nodes, a virtual machine is not`() async throws {
        let job = MachineJob.migrate(to: "pve2", whileRunning: true, localDisks: [:])
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/migrate").body == "target=pve2&online=1&with-local-disks=1")
        #expect(try await job.sent(on: .container, to: "POST /nodes/pve/lxc/109/migrate").body == "target=pve2&restart=1")
        #expect(try await MachineJob.migrate(to: "pve2", whileRunning: false, localDisks: nil).sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/migrate").body
            == "target=pve2")
    }

    @Test func `local disks go to the storages they are given on the other node`() async throws {
        let job = MachineJob.migrate(to: "pve2", whileRunning: true, localDisks: ["local-lvm": "data", "nvme": "nvme", "hdd": "slow"])
        #expect(try await job.sent(on: .virtualMachine, to: "POST /nodes/pve/qemu/109/migrate").body
            == "target=pve2&online=1&with-local-disks=1&targetstorage=hdd%3Aslow%2Clocal-lvm%3Adata")
        #expect(try await job.sent(on: .container, to: "POST /nodes/pve/lxc/109/migrate").body == "target=pve2&restart=1&target-storage=hdd%3Aslow%2Clocal-lvm%3Adata")
    }

    @Test func `a deletion says what it takes and what it leaves`() async throws {
        #expect(try await MachineJob.delete(forgets: true, destroysUnlistedDisks: false).sent(on: .virtualMachine, to: "DELETE /nodes/pve/qemu/109").query
            == "purge=1&destroy-unreferenced-disks=0")
        #expect(try await MachineJob.delete(forgets: false, destroysUnlistedDisks: true).sent(on: .container, to: "DELETE /nodes/pve/lxc/109").query
            == "purge=0&destroy-unreferenced-disks=1")
    }

    @Test func `an answer that is not a job is reported`() async throws {
        let server = try StubServer("POST /nodes/pve/qemu/110/status/start", .data("null"))
        await #expect(throws: ProxmoxError.unexpectedResponse("/nodes/pve/qemu/110/status/start: missing")) {
            try await server.client.launch(.power(.start), on: .sample(.virtualMachine, id: 110))
        }
    }

    @Test func `the next free number, and a new cloud-init drive`() async throws {
        let server = try StubServer(["GET /cluster/nextid": [.data(#""111""#)], "PUT /nodes/pve/qemu/109/cloudinit": [.data("null")]])
        #expect(try await server.client.nextMachineID() == 111)
        try await server.client.regenerateCloudInit(of: .sample(.virtualMachine))
        #expect(server.requests.count == 2)
    }
}

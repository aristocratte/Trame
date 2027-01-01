import ProxmoxKit
import Testing
@testable import Trame

struct PlannedFileTests {
    @Test func `what can only be chosen when a container is made is kept until then`() throws {
        let draft = NewMachine()
        draft.begin(with: .stored("local:vztmpl/debian.tar.zst"), proposing: Configuration(["unprivileged": "1", "rootfs": "local-lvm:8", "cmode": "shell"]))
        draft.number = "102"
        draft.file[.name(of: .container)] = "web"
        #expect(draft.file[.isUnprivileged])
        #expect(draft.order(beside: [])?.configuration[.isUnprivileged] == true)
    }
}

struct PreparedMachineTests {
    private func draft(_ options: [String: String] = [:]) -> NewMachine {
        let draft = NewMachine()
        draft.begin(with: .stored("local:vztmpl/debian.tar.zst"), proposing: Configuration(["rootfs": "local-lvm:8", "cmode": "shell", "memory": "512", "onboot": "1"].merging(options) { $1 }))
        draft.number = "102"
        draft.file[.name(of: .container)] = "web"
        return draft
    }

    @Test func `a system and a name are enough`() {
        #expect(draft().lack(beside: []) == nil)
        let bare = NewMachine()
        #expect(bare.lack(beside: []) == .system)
        #expect(bare.order(beside: []) == nil)
    }

    @Test func `what is lacking is said one thing at a time`() {
        let draft = draft()
        draft.file[.name(of: .container)] = ""
        #expect(draft.lack(beside: []) == .name)
        draft.file[.name(of: .container)] = "web"
        draft.number = "109"
        #expect(draft.lack(beside: [.sample(id: 109, name: "intranet")]) == .number("Pris par intranet"))
        draft.number = "102"
        draft.password = "abc"
        #expect(draft.lack(beside: []) == .longerPassword)
        draft.file["rootfs"] = nil
        #expect(draft.lack(beside: []) == .disk)
    }

    @Test func `nobody is shut out of a new container`() {
        let draft = draft()
        draft.file[.consoleMode] = "tty"
        #expect(draft.lack(beside: []) == .access)
        draft.password = "secret"
        #expect(draft.lack(beside: []) == nil)
    }

    @Test func `another system changes what was proposed, never what was chosen`() {
        let draft = draft()
        draft.file[.cores] = 4
        draft.begin(with: .stored("local:vztmpl/nextcloud.tar.zst"), proposing: Configuration(["rootfs": "local-lvm:8", "memory": "1024", "cores": "2"]))
        #expect(draft.file[.memory] == 1 << 30)
        #expect(draft.file[.cores] == 4)
    }

    @Test func `the name and what both kinds share go along from one to the other`() {
        let draft = draft()
        draft.file[.startsAtBoot] = false
        draft.change(to: .virtualMachine)
        draft.begin(with: nil, proposing: Configuration(["onboot": "1", "scsi0": "local-lvm:32"]))
        #expect(draft.name == "web")
        #expect(!draft.file[.startsAtBoot])
        #expect(draft.lack(beside: []) == nil)
        draft.change(to: .container)
        #expect(draft.source?.volume == "local:vztmpl/debian.tar.zst")
    }
}

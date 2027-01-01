import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    func power(_ action: PowerAction, of machine: MachineCopy) throws(ProxmoxError) -> Work {
        if action.needsVirtualMachine, machine.kind == .container { throw .rejected("Only a virtual machine can do that.") }
        try machine.check(action)
        switch action {
        case .start, .resume:
            return machine.run == nil ? start(machine) : resume(machine, action)
        case .shutdown, .stop:
            return Work(machine.taskPrefix + "\(action)", on: machine, seconds: action == .stop ? 1 : 2.5) { machine, storages in machine.turnOff(&storages) }
        case .reboot:
            return Work(machine.taskPrefix + "reboot", on: machine, seconds: 3) { machine, storages in
                machine.turnOff(&storages)
                machine.start()
            }
        case .reset:
            // The system inside starts again. The machine around it does not, nor does it take what waits for that.
            return Work("qmreset", on: machine) { _, _ in }
        case .pause:
            return Work("qmpause", on: machine) { machine, _ in machine.run?.state = .paused }
        case .hibernate:
            return try hibernate(machine)
        }
    }

    private func start(_ machine: MachineCopy) -> Work {
        let configuration = machine.configuration
        var log = configuration.disks.contains(where: \.isCloudInit) ? ["generating cloud-init ISO"] : []
        let firmware = Fields(configuration["efidisk0"] ?? "")
        if firmware["pre-enrolled-keys"] == "1", firmware["ms-cert"] != "2023k" { log += WorkLog.oldCertificates(in: machine.id) }
        if let reason = obstacle(to: machine) { return .failing(machine.taskPrefix + "start", on: machine, because: reason, log: log) }
        return Work(machine.taskPrefix + "start", on: machine, seconds: 1.5, log: log) { machine, _ in machine.start() }
    }

    /// What keeps a machine from starting. Proxmox lets one be set up like that, and only looks then.
    private func obstacle(to machine: MachineCopy) -> String? {
        let (configuration, host) = (machine.configuration, RecordedServer.host)
        // The drive of cloud-init is made again.
        if let missing = configuration.disks.first(where: { $0.storage != nil && !$0.isCloudInit && $0.use != .unused && storages[$0.volume] == nil }) {
            return "volume '\(missing.volume)' does not exist"
        }
        guard machine.kind == .virtualMachine else { return nil }
        if configuration[.sockets] * (configuration[.cores] ?? 1) > host.threads { return "MAX \(host.threads) vcpus allowed per VM on this node" }
        return configuration[.memory] > host.memory + RecordedServer.details.swap.total ? "start failed: QEMU exited with code 1" : nil
    }

    private func resume(_ machine: MachineCopy, _ action: PowerAction) -> Work {
        Work("qm\(action)", on: machine, log: machine.isAsleep ? ["Resuming suspended VM", "Resumed VM, removing state"] : []) { machine, storages in
            if case .asleep(let memory) = machine.run?.state {
                storages[memory] = nil
                machine.run?.figures = .unknown(since: .now)
            }
            machine.run?.state = .going
        }
    }

    private func hibernate(_ machine: MachineCopy) throws(ProxmoxError) -> Work {
        let name = "suspend-\(Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))"
        let storage = try memoryStorage(of: machine)
        return Work("qmsuspend", on: machine, seconds: 3, lock: "suspending", log: ["State saved, quitting"]) { (machine, storages) throws(ProxmoxError) in
            let memory = try storages.allocateMemory(of: machine, on: storage, named: name)
            machine.run?.state = .asleep(on: memory.id)
        }
    }

    /// Where the memory of a virtual machine goes when it is kept.
    func memoryStorage(of machine: MachineCopy) throws(ProxmoxError) -> String {
        let chosen = machine.current[.stateStorage]
        let storage = chosen.isEmpty ? machine.current.volumes.first?.storage ?? "local" : chosen
        try storages.check(storage, accepts: .virtualMachineDisk)
        return storage
    }
}

nonisolated extension MachineCopy {
    fileprivate func check(_ action: PowerAction) throws(ProxmoxError) {
        let isPaused = if case .paused = run?.state { true } else { false }
        switch action {
        case .start:
            if isTemplate { throw .rejected("you can't start a \(kind == .container ? "CT" : "vm") if it's a template") }
            if isOn { throw .rejected("\(label) \(id) already running") }
        case .resume:
            if run == nil { throw .rejected("\(label) \(id) not running") }
        case .shutdown, .reboot:
            if isPaused { throw .rejected("VM is paused - cannot shutdown") }
            fallthrough
        case .stop, .reset, .pause, .hibernate:
            if !isOn { throw .rejected("\(label) \(id) not running") }
        }
    }

    /// Once off, it takes what was waiting.
    mutating func turnOff(_ storages: inout StorageCopies) {
        let last = current.disks
        run = nil
        keepUnplugged(last.map(\.volume), on: &storages)
    }
}

nonisolated extension StorageCopies {
    /// Proxmox sets aside twice the memory and a little more, since the machine goes on while it is copied.
    mutating func allocateMemory(of machine: MachineCopy, on storage: String, named name: String) throws(ProxmoxError) -> VolumeCopy {
        let held = if case .measured(let load, _) = machine.run?.figures { load.memory } else { Int64(0) }
        return try allocate(
            .virtualMachineDisk, of: machine.current[.memory] * 2 + 500 << 20, holding: held, for: machine.id, on: storage, named: "vm-\(machine.id)-state-\(name)"
        )
    }
}

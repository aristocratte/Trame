/// The call that starts a job.
struct JobRequest {
    let method: ProxmoxAPI.Method
    let path: [String]
    var parameters: Parameters = [:]
}

extension MachineJob {
    /// Virtual machines and containers do the same things, under names that differ.
    func request(on machine: Machine) throws(ProxmoxError) -> JobRequest {
        let isContainer = machine.kind == .container
        switch self {
        case .power(let action):
            return try action.request(on: machine)
        case .shutDown(let terms):
            var request = try PowerAction.shutdown.request(on: machine)
            request.parameters["timeout"] = terms.delay.map(String.init)
            request.parameters["forceStop"] = terms.cutsPower ? "1" : nil
            return request

        case .takeSnapshot(let name, let notes, let keepsMemory):
            var parameters: Parameters = ["snapname": name]
            parameters["description"] = notes.isEmpty ? nil : notes
            parameters["vmstate"] = keepsMemory && !isContainer ? "1" : nil
            return JobRequest(method: .post, path: machine.path + ["snapshot"], parameters: parameters)
        case .restoreSnapshot(let name):
            return JobRequest(method: .post, path: machine.path + ["snapshot", name, "rollback"])
        case .deleteSnapshot(let name):
            return JobRequest(method: .delete, path: machine.path + ["snapshot", name])

        case .backUp(let options):
            return JobRequest(method: .post, path: ["nodes", machine.node, "vzdump"], parameters: options.parameters(for: machine))
        case .restoreBackup(let backup, let target):
            var parameters: Parameters = ["vmid": String(busyMachine(on: machine.id)), (isContainer ? "ostemplate" : "archive"): backup]
            parameters["restore"] = isContainer ? "1" : nil
            switch target {
            case .sameMachine: parameters["force"] = "1"
            // Without `force`, Proxmox refuses a number that is taken.
            case .newMachine(_, let keepsAddresses): parameters["unique"] = keepsAddresses ? nil : "1"
            }
            return JobRequest(method: .post, path: ["nodes", machine.node, machine.kind.rawValue], parameters: parameters)
        case .restoreChanged(let backup, let target, let changes):
            var request = try MachineJob.restoreBackup(backup, to: target).request(on: machine)
            changes.write(in: &request.parameters, for: machine.kind)
            return request

        case .growDisk(let disk, let size):
            return JobRequest(method: .put, path: machine.path + ["resize"], parameters: ["disk": disk, "size": String(size)])
        case .moveDisk(let disk, let storage, let deletesOriginal):
            let noun = machine.kind.diskNoun
            var parameters: Parameters = [noun: disk, "storage": storage]
            parameters["delete"] = deletesOriginal ? "1" : nil
            return JobRequest(method: .post, path: machine.path + ["move_\(noun)"], parameters: parameters)
        case .convertDisk(let disk, let format, let storage, let deletesOriginal):
            if isContainer { throw .rejected(PowerAction.onlyForVirtualMachines) }
            var request = try MachineJob.moveDisk(disk, to: storage, deletesOriginal: deletesOriginal).request(on: machine)
            request.parameters["format"] = format.rawValue
            return request
        case .giveDisk(let disk, let target, let slot):
            let noun = machine.kind.diskNoun
            return JobRequest(
                method: .post, path: machine.path + ["move_\(noun)"],
                parameters: [noun: disk, "target-vmid": String(target), "target-\(noun)": slot]
            )

        case .clone(let options):
            return JobRequest(method: .post, path: machine.path + ["clone"], parameters: options.parameters(for: machine.kind))
        case .convertToTemplate:
            return JobRequest(method: .post, path: machine.path + ["template"])
        case .migrate(let node, let whileRunning, let localDisks):
            var parameters: Parameters = ["target": node]
            parameters[isContainer ? "restart" : "online"] = whileRunning ? "1" : nil
            // A container always takes them along.
            parameters["with-local-disks"] = localDisks != nil && !isContainer ? "1" : nil
            // `local-lvm:data`. One that is not named keeps its name.
            let moves = (localDisks ?? [:]).filter { $0.key != $0.value }.map { "\($0.key):\($0.value)" }
            parameters[isContainer ? "target-storage" : "targetstorage"] = Set(moves).listed
            return JobRequest(method: .post, path: machine.path + ["migrate"], parameters: parameters)

        case .delete(let forgets, let destroysUnlistedDisks):
            // Both are spelled out: what Proxmox destroys unless told otherwise has changed from one version to the next.
            return JobRequest(
                method: .delete, path: machine.path,
                parameters: ["purge": forgets ? "1" : "0", "destroy-unreferenced-disks": destroysUnlistedDisks ? "1" : "0"]
            )
        }
    }
}

extension PowerAction {
    fileprivate static let onlyForVirtualMachines = "Only a virtual machine can do that."

    fileprivate func request(on machine: Machine) throws(ProxmoxError) -> JobRequest {
        // Suspending a container exists, and is something else: an experimental dump of its processes that turns it off.
        if needsVirtualMachine, machine.kind == .container { throw .rejected(Self.onlyForVirtualMachines) }
        let (command, parameters): (String, Parameters) = switch self {
        case .start: ("start", [:])
        case .shutdown: ("shutdown", [:])
        case .reboot: ("reboot", [:])
        // Otherwise it waits behind a shutdown that is still trying.
        case .stop: ("stop", ["overrule-shutdown": "1"])
        case .reset: ("reset", [:])
        case .pause: ("suspend", [:])
        case .resume: ("resume", [:])
        case .hibernate: ("suspend", ["todisk": "1"])
        }
        return JobRequest(method: .post, path: machine.path + ["status", command], parameters: parameters)
    }
}

extension BackupOptions {
    fileprivate func parameters(for machine: Machine) -> Parameters {
        var parameters: Parameters = [
            "vmid": String(machine.id), "storage": storage, "mode": mode.rawValue, "compress": compression.rawValue,
            // Unless told otherwise, Proxmox also deletes the older backups that the rules of the storage no longer want.
            "remove": "0",
        ]
        parameters["notes-template"] = notes.isEmpty ? nil : Self.template(for: notes)
        parameters["protected"] = isProtected ? "1" : nil
        return parameters
    }

    /// Proxmox takes notes as a template: a single line, where `\n` starts another and `{{vmid}}` is replaced.
    private static func template(for notes: String) -> String {
        notes.replacing("\\", with: "\\\\")
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: "\\n")
            // Nothing escapes braces: an invisible character between the first two keeps them from being read.
            .replacing(/\{\{(?=[^\s{}]+\}\})/, with: "{\u{2060}{")
    }
}

extension CloneOptions {
    fileprivate func parameters(for kind: Machine.Kind) -> Parameters {
        var parameters: Parameters = ["newid": String(id), "full": isFull ? "1" : "0"]
        parameters[Setting.name(of: kind).option] = name.isEmpty ? nil : name
        // A linked clone stays on the storage of its template.
        parameters["storage"] = isFull ? storage : nil
        parameters["snapname"] = snapshot
        parameters["target"] = node
        // The volumes of a container are not files.
        parameters["format"] = isFull && kind == .virtualMachine ? format?.rawValue : nil
        parameters["pool"] = pool
        parameters["bwlimit"] = isFull ? bandwidth.map(String.init) : nil
        return parameters
    }
}

extension RestoreChanges {
    fileprivate func write(in parameters: inout Parameters, for kind: Machine.Kind) {
        parameters["storage"] = storage
        parameters[Setting.name(of: kind).option] = name
        parameters["cores"] = cores.map(String.init)
        parameters["memory"] = memory.map { String($0 >> 20) }
        switch kind {
        case .virtualMachine:
            parameters["sockets"] = sockets.map(String.init)
            parameters["live-restore"] = startsMeanwhile ? "1" : nil
        case .container:
            parameters["unprivileged"] = isUnprivileged.map { $0 ? "1" : "0" }
        }
        parameters["pool"] = pool
        parameters["bwlimit"] = bandwidth.map(String.init)
    }
}

extension Machine.Kind {
    /// What a disk is called when it moves.
    fileprivate var diskNoun: String {
        switch self {
        case .virtualMachine: "disk"
        case .container: "volume"
        }
    }
}

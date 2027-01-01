import ProxmoxKit

/// A machine that comes back from a backup, although it is gone.
nonisolated struct RestoreRecipe: MachineRecipe {
    let machine: Machine
    private let backup: Volume.ID
    let title = "Restauration"
    let taskKind = "restore"
    let system: SystemSource? = nil
    let startsAfter = false

    /// `nil` for a file whose name does not say what kind of machine it holds.
    init?(_ volume: Volume, on storage: Storage, as id: Machine.ID) {
        guard volume.kind == .backup, let kind: Machine.Kind = volume.id.contains("vzdump-lxc-") || volume.id.contains(":backup/ct/") ? .container : volume.id.contains("vzdump-qemu-") || volume.id.contains(":backup/vm/") ? .virtualMachine : nil else { return nil }
        // Its notes most often start with its name.
        let name = volume.notes?.split(whereSeparator: \.isWhitespace).first.map(String.init)
        machine = Machine(id: id, node: storage.node, kind: kind, name: name ?? "Machine \(id)", state: .stopped, limits: .init(cores: 0, memory: 0, disk: 0), tags: [], lock: nil)
        backup = volume.id
    }

    private init(_ other: RestoreRecipe, as id: Machine.ID) {
        let old = other.machine
        machine = Machine(id: id, node: old.node, kind: old.kind, name: old.name, state: .stopped, limits: old.limits, tags: [], lock: nil)
        backup = other.backup
    }

    func numbered(_ id: Machine.ID) -> RestoreRecipe { RestoreRecipe(self, as: id) }

    func ask(_ link: any ServerLink) async throws(ProxmoxError) -> TaskID {
        // Nobody else has its addresses any more.
        try await link.launch(.restoreBackup(backup, to: .newMachine(machine.id, keepsAddresses: true)), on: machine)
    }
}

import ProxmoxKit

/// How much room the backups of some machines take, as far as anybody can tell before they are made.
nonisolated struct BackupWeight: Hashable, Sendable {
    /// Bytes for one backup of each machine, at the very least.
    let each: Int64
    /// What the storage has left.
    let free: Int64

    /// A backup weighs about what the last one did, or half of what a container holds. A virtual machine that was never backed up says nothing.
    init(of machines: [Machine], latest: [Machine.ID: Volume], on storage: Storage?) {
        each = machines.reduce(0) { $0 + (latest[$1.id]?.size ?? ($1.load?.disk ?? 0) / 2) }
        free = storage?.usage?.free ?? 0
    }

    init(each: Int64, free: Int64) { (self.each, self.free) = (each, free) }

    func total(keeping count: Int) -> Int64 { each * Int64(count) }
    func fits(keeping count: Int) -> Bool { total(keeping: count) <= free }

    /// The most generous of the usual choices that has a chance to fit, with a fifth of the room left alone.
    var proposal: Retention {
        let choices: [(Retention, count: Int)] = [
            (Retention([.daily: 7, .weekly: 4, .monthly: 6]), 17), (Retention([.daily: 7, .weekly: 4]), 11), (Retention([.daily: 4, .weekly: 2]), 6), (Retention([.last: 3]), 3), (Retention([.last: 2]), 2),
        ]
        return choices.first { total(keeping: $0.count) <= free / 5 * 4 }?.0 ?? Retention([.last: 1])
    }
}

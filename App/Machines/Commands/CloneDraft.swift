import ProxmoxKit

/// A clone as it is being filled in. It only becomes `CloneOptions` once Proxmox would accept it.
nonisolated struct CloneDraft {
    var name: String
    /// As it is typed.
    var number = ""
    /// Otherwise it only keeps what differs from the template it comes from.
    var isFull: Bool
    /// `nil`: each disk stays on the storage of the original.
    var storage: String?
    /// `nil`: as the original, or as its storage wants it.
    var format: DiskFormat?
    /// `nil`: the present.
    var snapshot: Snapshot.ID?
    /// `nil`: the host of the original.
    private(set) var node: Node.ID?
    var pool: ResourcePool.ID?
    /// In KiB a second.
    var bandwidth: Int?

    /// A linked clone is what Proxmox makes of a template unless told otherwise, and it takes a second.
    init(of machine: Machine, beside others: [Machine]) {
        name = machine.nameOfCopy(beside: others)
        isFull = machine.state != .template
    }

    /// `nil` puts each disk where the original is.
    mutating func put(on storage: Storage?) { (self.storage, format) = (storage?.name, storage?.bestFormat) }

    /// Another host may not reach the storage that was chosen.
    mutating func send(to node: Node.ID?) {
        self.node = node
        put(on: nil)
    }

    /// Why Proxmox would turn the name down.
    var nameFlaw: String? { Machine.nameFlaw(in: name) }

    /// Why Proxmox would turn the number down.
    func numberFlaw(beside others: [Machine]) -> String? {
        Machine.numberFlaw(in: number, beside: others)
    }

    func options(beside others: [Machine]) -> CloneOptions? {
        guard let id = Int(number), nameFlaw == nil, numberFlaw(beside: others) == nil else { return nil }
        var options = CloneOptions(id: id, name: name, isFull: isFull, storage: isFull ? storage : nil, snapshot: snapshot)
        (options.node, options.pool) = (node, pool)
        if isFull { (options.format, options.bandwidth) = (format, bandwidth) }
        return options
    }
}

// The name of a machine made after another one, by a clone or from a backup.

nonisolated extension Machine {
    /// Why Proxmox would turn down a name for a machine. `nil` when it would take it.
    static func nameFlaw(in text: String) -> String? {
        // Parts separated by dots. Each starts and ends with a letter or a digit.
        let isHostName = text.count <= 253 && text.split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
            $0.count <= 63 && $0.wholeMatch(of: /[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?/) != nil
        }
        return isHostName ? nil : "Des lettres, des chiffres et des tirets"
    }

    /// `web-copie`, then `web-copie-2`. A machine without a name is shown as `VM 110`, which is not one.
    func nameOfCopy(beside others: [Machine]) -> String {
        let taken = Set(others.map(\.name))
        let copy = name.replacing(/[^A-Za-z0-9.-]/, with: "-") + "-copie"
        if !taken.contains(copy) { return copy }
        return (2...).lazy.map { "\(copy)-\($0)" }.first { !taken.contains($0) } ?? copy
    }
}

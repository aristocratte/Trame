import Foundation
import ProxmoxKit

/// A machine's setup in a few words, one line for each part.
nonisolated extension Configuration {
    /// `6 cœurs, host`, `2 × 4 cœurs, limite 1,5`
    func processorWords(for kind: Machine.Kind) -> String {
        let cores = self[.cores] ?? (kind == .virtualMachine ? 1 : nil)
        guard let cores else { return "Tous ceux de l’hôte" }
        let sockets = kind == .virtualMachine ? self[.sockets] : 1
        var words = ["\(sockets > 1 ? "\(sockets) × " : "")\(cores)\u{00A0}\(cores * sockets < 2 ? "cœur" : "cœurs")"]
        if kind == .virtualMachine { words.append(self[.processorModel]) }
        if let limit = self[.processorLimit], limit > 0 { words.append("limite \(Amount.number(limit))") }
        return words.joined(separator: ", ")
    }

    /// `2 à 10 Go`, `4 Go, swap 188 / 512 Mo`
    ///
    /// - Parameter used: what a container that is on takes of its swap.
    func memoryWords(for kind: Machine.Kind, swap used: Usage? = nil) -> String {
        let memory = self[.memory]
        switch kind {
        case .container:
            let swap = self[.swap]
            if let used { return "\(Amount.text(memory)), swap \(Amount.text(used.used, of: used.total))" }
            return swap > 0 ? "\(Amount.text(memory)), swap \(Amount.text(swap))" : Amount.text(memory)
        case .virtualMachine:
            guard let least = self[.minimumMemory], least > 0, least < memory else { return Amount.text(memory) }
            return "\(Amount.text(least)) à \(Amount.text(memory))"
        }
    }

    /// Those that hold data: not the installers, nor the small ones the firmware keeps.
    var dataDisks: [Disk] {
        disks.filter { disk in
            switch disk.use {
            case .data, .folder: true
            case .media, .firmware, .trustedModule, .unused: false
            }
        }
    }

    /// `80 Go sur local-lvm`, `3 disques, 240 Go`
    var diskWords: String {
        let disks = dataDisks
        guard let first = disks.first else { return "Aucun" }
        let size = Amount.text(disks.compactMap(\.size).reduce(0, +))
        return disks.count > 1 ? "\(disks.count) disques, \(size)" : [size, first.storage].compactMap(\.self).joined(separator: " sur ")
    }
}

nonisolated extension NetworkCard {
    /// `eth0 sur vmbr0, VLAN 20`
    var words: String {
        let place = bridge.map { "\(name) sur \($0)" } ?? "\(name), sans pont"
        return vlan.map { "\(place), VLAN \($0)" } ?? place
    }
}

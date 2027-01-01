import Foundation
import ProxmoxKit

extension NewMachine {
    /// Fills in what nobody has said yet: the host with the most memory left, the first number that is free, the keys of last time.
    func fillIn(from session: ServerSession, beside snapshot: ClusterSnapshot) async {
        // Without a host, nobody has seen this one yet.
        if node.isEmpty {
            node = snapshot.nodes.max { $0.freeMemory < $1.freeMemory }?.id ?? ""
            keys = KeysOfLastTime().text
        }
        // One that somebody else has taken since is of no use.
        if number.isEmpty || Machine.numberFlaw(in: number, beside: snapshot.machines) != nil { await number(from: session, beside: snapshot.machines) }
    }

    private func number(from session: ServerSession, beside machines: [Machine]) async {
        let typed = number
        let next = try? await session.link.nextMachineID()
        // Somebody may have typed one in the meantime.
        guard number == typed else { return }
        number = String(next ?? (100...).first { id in !machines.contains { $0.id == id } } ?? 100)
    }

    /// After another host has been chosen: what the first one alone had is looked for on this one.
    func settle(in snapshot: ClusterSnapshot, on offer: HostOffer?) {
        let storages = snapshot.diskStorages(for: machine)
        var configuration = file.configuration
        if let disk = configuration.mainDisk(in: kind), let roomiest = storages.roomiest, !storages.contains(where: { $0.name == disk.request.storage }) {
            configuration.moveMainDisk(to: roomiest.name, in: kind)
        }
        if let bridges = offer?.bridges, let first = bridges.first {
            for card in configuration.networkCards(in: kind) where !bridges.contains(where: { $0.name == card.bridge }) {
                configuration[.bridge(of: card.id)] = first.name
            }
        }
        file.take(configuration)
    }
}

/// The public keys that opened the last container. Anybody may read them: they are offered for the next one.
struct KeysOfLastTime {
    var defaults = UserDefaults.standard
    private static let key = "newMachine.keys"

    var text: String { defaults.string(forKey: Self.key) ?? "" }

    func keep(_ keys: String) { defaults.set(keys, forKey: Self.key) }
}

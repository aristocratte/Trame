import Foundation
import ProxmoxKit

/// What a host has to make machines of, and what it could fetch.
nonisolated struct SystemStock: Sendable {
    let host: Node.ID
    let containers: SystemShelf
    let virtualMachines: SystemShelf
    /// The disc that lets Windows use VirtIO.
    let drivers: Volume.ID?
    /// The first one of the host. `nil` when it has none, or when nobody knows.
    let bridge: String?
    /// Why nothing can be fetched for a container. `nil` when something can.
    let obstacle: String?
    /// The storages that did not answer, and why.
    let silences: [String: String]
    /// Whether everybody has answered.
    let isWhole: Bool

    subscript(kind: Machine.Kind) -> SystemShelf { kind == .container ? containers : virtualMachines }

    init(
        _ host: Node.ID, files: [Volume], catalogue: Reading<[ContainerTemplate]>, storages: [Storage], bridge: String?, silences: [String: String] = [:], isWhole: Bool = true
    ) {
        let shelf = storages.filter { $0.accepts.contains(.containerTemplate) && silences[$0.name] == nil }.roomiest
        (self.host, self.bridge, self.silences, self.isWhole) = (host, bridge, silences, isWhole)
        containers = SystemShelf(.container, volumes: files, catalogue: catalogue.value ?? [], storage: shelf)
        virtualMachines = SystemShelf(.virtualMachine, volumes: files, catalogue: [], storage: nil)
        drivers = files.filter(\.isWindowsDrivers).max { $0.name.compare($1.name, options: .numeric) == .orderedAscending }?.id
        obstacle = switch catalogue {
        case _ where shelf == nil: "Aucun stockage n’accepte de modèles de conteneur"
        case .failed(let reason): reason
        case .ready([]): "Le catalogue du serveur est vide\u{00A0}: Proxmox le remplit chaque nuit"
        case .pending: "Le catalogue du serveur se fait attendre"
        case .ready: nil
        }
    }
}

nonisolated extension SystemStock {
    private enum Answer: Sendable {
        case files(Storage, Reading<[Volume]>)
        case catalogue(Reading<[ContainerTemplate]>)
        case bridge(String?)
        /// Whoever has not answered by now is slow, and does not hold the others back.
        case enough
    }

    /// Asks for everything at once.
    ///
    /// - Parameters:
    ///   - patience: how long everybody is waited for.
    ///   - publish: gets the whole once everybody has answered, or what there is when patience runs out, and again each time somebody slower answers.
    @concurrent static func read(
        of host: Node.ID, on storages: [Storage], patience: Duration = .seconds(2),
        files: @escaping @Sendable (Storage) async throws(ProxmoxError) -> [Volume],
        catalogue: @escaping @Sendable () async throws(ProxmoxError) -> [ContainerTemplate],
        bridge: @escaping @Sendable () async throws(ProxmoxError) -> String?,
        publish: @MainActor (SystemStock) -> Void
    ) async {
        var found: [Storage.ID: [Volume]] = [:], silences: [String: String] = [:]
        var templates = Reading<[ContainerTemplate]>.pending, firstBridge: String?
        await withTaskGroup(of: Answer.self) { group in
            for storage in storages { group.addTask { .files(storage, await Reading { () async throws(ProxmoxError) in try await files(storage) }) } }
            group.addTask { .catalogue(await Reading(catalogue)) }
            group.addTask { .bridge(await Reading(bridge).value ?? nil) }
            group.addTask {
                try? await Task.sleep(for: patience)
                return .enough
            }

            var awaited = storages.count + 2, isOverdue = false
            for await answer in group {
                guard !Task.isCancelled else { break }
                switch answer {
                case .files(let storage, .failed(let reason)): silences[storage.name] = reason
                case .files(let storage, let files): found[storage.id] = files.value
                case .catalogue(let answer): templates = answer
                case .bridge(let name): firstBridge = name
                case .enough: isOverdue = true
                }
                if case .enough = answer {} else { awaited -= 1 }
                guard awaited == 0 || isOverdue else { continue }
                await publish(SystemStock(
                    host, files: found.values.flatMap(\.self), catalogue: templates, storages: storages, bridge: firstBridge, silences: silences, isWhole: awaited == 0
                ))
                if awaited == 0 { break }
            }
            group.cancelAll()
        }
    }
}

nonisolated extension [Storage] {
    var roomiest: Storage? { self.max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) } }
}

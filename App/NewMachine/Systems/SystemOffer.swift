import Foundation
import ProxmoxKit

/// Something a machine can start from, on a storage already or not.
nonisolated struct SystemOffer: Identifiable, Hashable, Sendable {
    let source: SystemSource
    let system: KnownSystem
    /// In bytes. `nil` when nobody knows before it is there: the catalogue does not say.
    var size: Int64?
    var addedAt: Date?
    /// What else the catalogue says of it, `Trixie`, to find it by.
    var words = ""

    /// Where it is, or will be: the same file is the same offer once it has been fetched.
    var id: Volume.ID { source.volume }

    var isStored: Bool {
        if case .stored = source { true } else { false }
    }
}

nonisolated extension SystemOffer {
    init(_ volume: Volume, words: String = "") {
        self.init(source: .stored(volume.id), system: KnownSystem(file: volume.name), size: volume.size, addedAt: volume.createdAt, words: words)
    }

    init(_ template: ContainerTemplate, to storage: Storage) {
        self.init(source: .download(.template(template.id), to: storage), system: KnownSystem(file: template.id), words: template.words)
    }

    init(_ installer: RemoteFile, to storage: Storage) {
        self.init(source: .download(.installer(installer), to: storage), system: KnownSystem(file: installer.name), size: installer.size)
    }

    /// From what a machine being prepared remembers of its own.
    init(_ source: SystemSource) {
        self.init(source: source, system: KnownSystem(file: source.volume.fileName))
        if case .download(.installer(let file), _) = source { size = file.size }
    }
}

nonisolated extension SystemSource {
    /// `Debian 13`, `Ubuntu 22.04.5`, or the name of the file when nobody here knows it.
    var title: String { KnownSystem(file: volume.fileName).title }
}

nonisolated extension ContainerTemplate {
    fileprivate var words: String { "\(headline) \(details)" }
}

nonisolated extension Volume {
    /// `virtio-win-0.1.285.iso`: what Windows needs to see a disk on VirtIO, and nothing to start from.
    var isWindowsDrivers: Bool { kind == .installer && name.lowercased().hasPrefix("virtio-win") }
}

/// The systems there are for one kind of machine.
nonisolated struct SystemShelf: Hashable, Sendable {
    /// On the storages of the host.
    let stored: [SystemOffer]
    /// In the catalogue, and not on the storages.
    let fetchable: [SystemOffer]

    /// - Parameter storage: takes what is fetched. `nil` when nothing can be.
    init(_ kind: Machine.Kind, volumes: [Volume], catalogue: [ContainerTemplate], storage: Storage?) {
        switch kind {
        case .virtualMachine:
            stored = volumes.filter { $0.kind == .installer && !$0.isWindowsDrivers }.map { SystemOffer($0) }.arranged
            fetchable = []
        case .container:
            let entries = Dictionary(catalogue.map { ($0.id, $0) }) { first, _ in first }
            let templates = volumes.filter { $0.kind == .containerTemplate }
            stored = templates.map { SystemOffer($0, words: entries[$0.name]?.words ?? "") }.arranged
            let names = Set(templates.map(\.name))
            fetchable = storage.map { storage in catalogue.filter { !names.contains($0.id) }.map { SystemOffer($0, to: storage) }.arranged } ?? []
        }
    }

    var all: [SystemOffer] { stored + fetchable }

    /// What a machine starts from unless told otherwise: Debian, or the last system that was added.
    var usual: SystemOffer? {
        let latest = stored.filter { $0.system.application == nil }.max { ($0.addedAt ?? .distantPast) < ($1.addedAt ?? .distantPast) }
        return stored.newest("Debian") ?? latest ?? fetchable.newest("Debian")
    }

    /// The few to choose from at a glance: those the host has, then the usual ones it can fetch.
    ///
    /// - Parameter guests: the first of these that is not among them takes the last place.
    func shown(_ places: Int, with guests: [SystemOffer]) -> [SystemOffer] {
        // Older ones are for the catalogue: nobody without Debian 11 misses it.
        let missing = Distribution.usual.compactMap(all.newest).filter { offer in
            !stored.contains { ($0.system.name, $0.system.version) == (offer.system.name, offer.system.version) }
        }
        let shown = Array((stored + missing).prefix(places))
        guard let guest = guests.first(where: { guest in !shown.contains { $0.id == guest.id } }) else { return shown }
        return shown.prefix(places - 1) + [all.first { $0.id == guest.id } ?? guest]
    }
}

nonisolated extension [SystemOffer] {
    /// The newest of each system first, the best known ahead, then the ones before.
    fileprivate var arranged: [SystemOffer] {
        let ranked = Dictionary(grouping: self, by: \.system.name).flatMap { name, offers in
            offers.sorted { KnownSystem.areInOrder($1.system, $0.system) }.enumerated().map { (age: $0, rank: Distribution.rank(of: name), offer: $1) }
        }
        return ranked.sorted { ($0.age, $0.rank, $0.offer.id) < ($1.age, $1.rank, $1.offer.id) }.map(\.offer)
    }

    /// Of a plain system, by its name.
    fileprivate func newest(_ name: String) -> SystemOffer? {
        filter { $0.system.name == name && $0.system.application == nil }.max { KnownSystem.areInOrder($0.system, $1.system) }
    }
}

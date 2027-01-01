import ProxmoxKit
import SwiftUI

/// Something the search leads to.
struct PaletteItem: Identifiable {
    let target: Target
    let title: String
    let symbol: String
    let tint: Color?
    /// What Proxmox calls it: `VM 110`, `onboot`.
    let name: String
    /// What is worth knowing before going there: what is left on a storage, what a setting is at.
    let detail: String?
    let text: SearchText

    var id: Target { target }

    enum Target: Hashable {
        case place(Place)
        /// On the server on show.
        case newMachine
        /// Of the machine on show, like those below.
        case tab(MachineTab)
        case command(MachineCommand)
        case setting(OptionEntry.ID, on: MachineTab)
    }

    /// - Parameter owner: what it belongs to, in all the words people have for it.
    init(
        _ target: Target, _ title: String, _ symbol: String, tint: Color? = nil, otherNames: [String] = [], name: String = "", keywords: String = "",
        owner: String = "", detail: String? = nil
    ) {
        (self.target, self.title, self.symbol, self.tint, self.name, self.detail) = (target, title, symbol, tint, name, detail)
        text = SearchText(title: title, otherNames: otherNames, name: name, keywords: keywords, owner: owner)
    }
}

/// Items shown together before anything is typed.
struct PaletteSection: Identifiable {
    let title: String
    let items: [PaletteItem]

    var id: String { title }
}

// Where to go.

extension ServerSession {
    func machinePlaces(namingServer: Bool = false) -> [PaletteItem] {
        (snapshot?.machines ?? []).map { machine in
            PaletteItem(
                .place(Place(server: id, subject: .machine(machine.id))), machine.name, machine.symbol, tint: tint(of: machine), name: machine.reference,
                keywords: ([machine.kind.words] + machine.tags + (addresses[machine.id] ?? [])).joined(separator: " "),
                detail: namingServer ? "\(self.name)   \(machine.reference)" : machine.reference
            )
        }
    }

    func storagePlaces(namingServer: Bool = false) -> [PaletteItem] {
        guard let snapshot else { return [] }
        return snapshot.storages.map { storage in
            let detail: [String?] = [
                namingServer ? name : nil,
                // Each node of a cluster has its own `local-lvm`.
                snapshot.nodes.count > 1 && !storage.isShared ? storage.node : nil,
                storage.usage.map { "\(Amount.text($0.free)) libres" } ?? silence(of: storage).text,
            ]
            return PaletteItem(
                .place(Place(server: id, subject: .storage(storage.id))), storage.name, "internaldrive", otherNames: ["stockage"],
                keywords: "storage espace libre place \(storage.node) \(storage.contents)", detail: detail.compactMap(\.self).joined(separator: "   ")
            )
        }
    }

    /// The server itself, its parts, and what it has done.
    var ownPlaces: [PaletteItem] {
        [PaletteItem(
            .place(Place(server: id, subject: .server)), name, "server.rack", otherNames: ["serveur", "vue d’ensemble", "accueil"], keywords: "hôte nœud node",
            detail: version.map { "Proxmox VE \($0)" }
        )]
            // A machine has a console and a firewall too.
            + HostSection.allCases.map { section in
                PaletteItem(
                    .place(Place(server: id, subject: .host(section))), "\(section.title) du serveur", section.symbol, otherNames: section.otherNames,
                    keywords: section.keywords, owner: "\(name) hôte proxmox", detail: name
                )
            }
            + [PaletteItem(.place(Place(server: id, subject: .tasks)), "Toutes les tâches", "list.bullet", keywords: "tasks journal historique logs", detail: name)]
    }
}

extension PaletteItem {
    static let newMachine = PaletteItem(
        .newMachine, "Nouvelle machine", "plus", otherNames: ["créer une machine", "nouveau conteneur", "installer un système", "ajouter une machine", "create"],
        keywords: "new vm virtuelle qemu conteneur container ct lxc iso template modèle"
    )
}

extension Machine {
    /// All that people may call it.
    var words: String { "\(name) \(reference) \(kind.words)" }
}

extension Machine.Kind {
    fileprivate var words: String {
        switch self {
        case .virtualMachine: "machine virtuelle vm qemu"
        case .container: "machine conteneur container ct lxc"
        }
    }
}

extension Storage {
    /// What is kept there, in the words of who looks for it.
    fileprivate var contents: String {
        [(Volume.Kind.installer, "iso images installation"), (.backup, "sauvegardes backup"), (.containerTemplate, "modèles templates")]
            .filter { accepts.contains($0.0) }.map(\.1).joined(separator: " ")
    }
}

// What can be done to the machine on show, and set.

extension CommandTarget {
    /// Those that would go through now, and the one that is waiting for an answer: its question hangs on its row.
    func commands(keeping pending: MachineCommand?) -> [PaletteItem] {
        MachineCommand.allCases.filter { situation.allows($0) || $0 == pending }.map { command in
            PaletteItem(
                .command(command), command.menuTitle, command.symbol, otherNames: command.otherNames, name: command.name, owner: machine.words, detail: machine.name
            )
        }
    }

    /// The others, each with the reason why it would not.
    func refusedCommands(besides pending: MachineCommand?) -> [PaletteItem] {
        MachineCommand.allCases.filter { $0 != pending }.compactMap { command in
            situation.refusal(of: command).map {
                PaletteItem(.command(command), command.title, command.symbol, otherNames: command.otherNames, owner: machine.words, detail: $0)
            }
        }
    }

    var tabs: [PaletteItem] {
        MachineTab.allCases.map { PaletteItem(.tab($0), $0.title, $0.symbol, otherNames: $0.otherNames, keywords: $0.keywords, owner: machine.words) }
    }

    /// The parts of the page that have settings, those touched most often first.
    private static let holders: [(tab: MachineTab, parts: [any OptionHolder.Type])] = [
        (.options, [OptionsPage.self]),
        (.hardware, [
            ProcessorBlock.self, MemoryBlock.self, DrivesBlock.self, CardsBlock.self, DisplayBlock.self, FirmwareBlock.self, DevicesBlock.self,
        ]),
        (.summary, [NotesBlock.self]),
        (.firewall, [FirewallPage.self]),
    ]

    var settings: [PaletteItem] {
        Self.holders.flatMap { tab, parts in
            // Two rows of a page may set the same thing, or have the same name. « Pare-feu » is also the one of its tab.
            var (ids, titles): (Set<OptionEntry.ID>, Set<String>) = ([], [tab.title])
            let entries = parts.flatMap { $0.entries(for: machine.kind) }.filter { ids.insert($0.id).inserted && titles.insert($0.title).inserted }
            return entries.map { entry in
                PaletteItem(
                    .setting(entry.id, on: tab), entry.title, entry.symbol, otherNames: EverydayWords.names(of: entry), name: entry.id, keywords: entry.keywords,
                    owner: machine.words, detail: file.setup.value.flatMap { _ in PresentValue.text(of: entry, in: file.configuration) }
                )
            }
        }
    }
}

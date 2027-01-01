import ProxmoxKit
import SwiftUI

/// Something that shows up as a folder inside a container: a volume of a storage, or a folder of the server.
struct VolumeSheet: View {
    enum Purpose: Hashable {
        case newVolume
        case newFolder
        /// What is there already, or has been asked for here.
        case change(Disk.ID)
        case plugBack(Disk.ID)
    }

    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile
    let purpose: Purpose

    @State private var draft: PartDraft
    /// A folder of the server, apart from the draft: an equals sign in its name would be taken for something else.
    @State private var folder: String
    /// Apart too: half of one means nothing.
    @State private var owners: String

    init(session: ServerSession, snapshot: ClusterSnapshot, machine: Machine, file: MachineFile, purpose: Purpose) {
        (self.session, self.snapshot, self.machine, self.file, self.purpose) = (session, snapshot, machine, file, purpose)
        let taken = file.inventory.everything
        var draft = PartDraft(slot: DriveSlots(taken: taken).forVolume ?? "mp0")
        switch purpose {
        case .newVolume:
            let storages = snapshot.diskStorages(for: machine)
            let usual = taken.disks.lazy.compactMap(\.storage).first { name in storages.contains { $0.name == name } }
            draft[.volume(of: draft.slot)] = DiskRequest(storage: usual ?? storages.first?.name ?? "", size: 8).volume
            // Proxmox leaves it out unless told otherwise, and nobody expects that.
            draft[.isBackedUp(draft.slot)] = true
        case .newFolder: break
        case .change(let slot): draft = PartDraft(slot: slot, in: file.configuration)
        case .plugBack(let slot): draft[.volume(of: draft.slot)] = file.configuration.disk(slot)?.volume ?? ""
        }
        _draft = State(initialValue: draft)
        let volume = draft[.volume(of: draft.slot)]
        _folder = State(initialValue: volume.hasPrefix("/") ? volume : "")
        _owners = State(initialValue: draft[.ownerMap(of: draft.slot)].joined(separator: " "))
    }

    var body: some View {
        SheetFrame(title: title, symbol: isFolder ? "folder" : "internaldrive", confirmation: confirmation, isReady: isReady, width: 600) {
            if isFolder { draft[.volume(of: draft.slot)] = folder }
            draft[.ownerMap(of: draft.slot)] = TypingCheck.owners(in: owners)
            file.plug(draft)
        } content: {
            form
        }
        .environment(nil as MachineFile?)
    }

    @ViewBuilder private var form: some View {
        if let request {
            Field(title: "Stockage") {
                StorageCards(storages: storages, added: request.bytes, selection: Binding { request.storage } set: { storage in ask { $0.storage = storage } })
            }
            Field(title: "Taille") {
                DiskSizeField(size: Binding { request.size } set: { size in ask { $0.size = size } }, scale: SizeScale(current: 0, free: storage?.freeSpace ?? 0), storage: request.storage)
            }
        }
        if !isRoot {
            HStack(alignment: .top, spacing: 16) {
                if isFolder {
                    Field(title: "Sur le serveur") {
                        CheckedEntry(title: "Sur le serveur", text: $folder, prompt: "/mnt/media", check: .path(folder))
                    }
                }
                Field(title: "Dans le conteneur") {
                    CheckedEntry(title: "Dans le conteneur", text: $draft.setting { .folder(of: $0) }, prompt: "/srv/data", check: inside)
                }
            }
        }
        options
    }

    @ViewBuilder private var options: some View {
        // The system disk has none of the others.
        if isRoot {
            fineOptions
        } else {
            OptionGrid(minimum: 230) {
                SwitchRow(OptionEntry(.isReadOnly(draft.slot), "Lecture seule", "pencil.slash"), isOn: $draft.setting { .isReadOnly($0) })
                if !isFolder {
                    SwitchRow(OptionEntry(.isBackedUp(draft.slot), "Dans les sauvegardes", "archivebox"), isOn: $draft.setting { .isBackedUp($0) })
                }
            }
            AdvancedFold { fineOptions }
        }
    }

    @ViewBuilder private var fineOptions: some View {
        let slot = draft.slot
        OptionGrid(minimum: 230) {
            SwitchRow(OptionEntry(.isReplicated(slot), "Dans la réplication", "arrow.triangle.2.circlepath"), isOn: $draft.setting { .isReplicated($0) })
            if isFolder {
                SwitchRow(OptionEntry(.isShared(slot), "Sur tous les nœuds", "point.3.connected.trianglepath.dotted"), isOn: $draft.setting { .isShared($0) })
                    .help("Shared\u{00A0}: pour un dossier déjà partagé par ailleurs. Proxmox ne le partage pas lui-même.")
            } else {
                SwitchRow(OptionEntry(.hasQuotas(slot), "Quotas par utilisateur", "gauge.with.dots.needle.33percent"), isOn: $draft.setting { .hasQuotas($0) })
                    .disabled(file[.isUnprivileged])
                    .help(file[.isUnprivileged] ? "Dans un conteneur privilégié seulement" : "Pas sur un stockage ZFS")
            }
            if !isRoot, session.version.isAtLeast("9.1.6") {
                SwitchRow(OptionEntry(.keepsFolderRights(slot), "Droits du dossier couvert", "folder.badge.person.crop"), isOn: $draft.setting { .keepsFolderRights($0) })
                    .help("Keep attributes\u{00A0}: le volume prend le propriétaire et les droits du dossier qu’il recouvre.")
            }
        }
        if !isFolder {
            Field(title: "Droits étendus (ACL)") {
                Segments(choices: [Choice(Bool?.none, "Selon le stockage"), Choice(true, "Activés"), Choice(false, "Désactivés")], selection: $draft.setting { .hasAccessLists($0) })
            }
        }
        Field(title: "Options de montage") {
            ToggleSet(choices: ["noatime", "lazytime", "nodev", "noexec", "nosuid", "discard"].map { Choice($0, $0) }, selection: $draft.setting { .mountOptions(of: $0) })
        }
        if session.version.isAtLeast("9.2") {
            Field(title: "Propriétaires des fichiers") {
                CheckedEntry(title: "Propriétaires des fichiers", text: $owners, prompt: "u:1000:100000:1", check: .ownerMap(owners))
                    .help("ID map\u{00A0}: utilisateur ou groupe, son numéro dans le conteneur, sur le disque, et combien se suivent.")
            }
        }
    }

    private var isRoot: Bool { draft.slot == "rootfs" }
    private var isFolder: Bool { purpose == .newFolder || draft[.volume(of: draft.slot)].hasPrefix("/") }
    private var request: DiskRequest? { DiskRequest(volume: draft[.volume(of: draft.slot)]) }
    private var storages: [Storage] { snapshot.diskStorages(for: machine) }
    private var storage: Storage? { storages.first { $0.name == request?.storage } }

    private func ask(_ change: (inout DiskRequest) -> Void) {
        guard var request else { return }
        change(&request)
        draft[.volume(of: draft.slot)] = request.volume
    }

    /// Two volumes cannot show up in the same place.
    private var inside: TypingCheck {
        let path = draft[.folder(of: draft.slot)]
        let other = file.inventory.everything.disks.first { $0.id != draft.slot && $0.use == .folder(path) }
        return other.map { .wrong("Déjà pris par \($0.id)") } ?? .path(path)
    }

    private var isReady: Bool {
        guard TypingCheck.ownerMap(owners).isAcceptable else { return false }
        if isRoot { return true }
        guard inside == .valid else { return false }
        return isFolder ? TypingCheck.path(folder) == .valid : request == nil || storage != nil
    }

    private var title: String {
        switch purpose {
        case .newVolume: "Nouveau volume"
        case .newFolder: "Dossier du serveur"
        case .change(let slot): slot == "rootfs" ? "Options du disque système" : "Options de \(slot)"
        case .plugBack: "Rebrancher \(draft[.volume(of: draft.slot)].fileName)"
        }
    }

    private var confirmation: String {
        switch purpose {
        case .newVolume, .newFolder: "Ajouter"
        case .change: "Valider"
        case .plugBack: "Rebrancher"
        }
    }
}

extension TypingCheck {
    /// `u:1000:100000:1 g:100:100100:50`, or `passthrough` alone.
    nonisolated static func ownerMap(_ text: String) -> TypingCheck {
        let example = "Comme u:1000:100000:1, ou passthrough"
        let owners = owners(in: text)
        if owners.isEmpty { return .empty }
        if owners == ["passthrough"] || owners.allSatisfy({ $0.wholeMatch(of: /[ug]:[0-9]+:[0-9]+:[1-9][0-9]*/) != nil }) { return .valid }
        let isBegun = owners.allSatisfy { $0.wholeMatch(of: /[ug](:[0-9]*){0,3}/) != nil } || "passthrough".hasPrefix(text)
        return isBegun ? .unfinished(example) : .wrong(example)
    }

    nonisolated static func owners(in text: String) -> [String] {
        text.split { " ;,".contains($0) }.map(String.init)
    }
}

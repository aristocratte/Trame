import ProxmoxKit
import SwiftUI
import UniformTypeIdentifiers

/// A storage and everything on it.
struct StoragePage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let storage: Storage

    @State private var volumes: Reading<[Volume]> = .pending
    /// `nil` for the first that holds something.
    @State private var chosen: VolumeFamily?
    @State private var sheet: Sheet?
    @State private var refusal: String?
    @State private var isChoosingFile = false
    @State private var isLeaving = false
    @Environment(\.addStorage) private var setUp
    @Environment(Navigator.self) private var navigator
    @Environment(MachineFiles.self) private var files

    private enum Sheet: Identifiable {
        case installer
        case catalogue(SystemStock)
        case prune
        case restore(MachineFile.Backup, Machine)

        var id: String {
            switch self {
            case .installer: "installer"
            case .catalogue: "catalogue"
            case .prune: "prune"
            case .restore(let backup, _): backup.id
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: snapshot.title(of: storage), state: storage.usage == nil ? session.silence(of: storage) : nil, facts: facts) {
                IconTile(symbol: "internaldrive", side: 42)
            } commands: {
                if storage.takesFiles { addMenu }
                if let setUp { Button("Réglages") { setUp(storage.name) }.buttonStyle(.secondary) }
                moreMenu
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.block) {
                    if let refusal { RefusalNotice(reason: refusal) { self.refusal = nil } }
                    if let usage = storage.usage {
                        Block(title: "Occupation", detail: Amount.percent(usage.fraction)) { Ticks(share: usage.fraction, color: Metric.disk.color, height: 22) }
                    }
                    let sending = session.uploads.all.filter { $0.storage == storage.id }
                    if !sending.isEmpty { Block(title: "Envois") { ForEach(sending) { UploadRow(uploads: session.uploads, upload: $0) } } }
                    ReadingView(reading: volumes) { contents($0) }
                }
                .padding(.horizontal, Spacing.page)
                .padding(.top, 14)
                .padding(.bottom, Spacing.page)
            }
            .scrollIndicators(.never)
        }
        .task(id: Occasion(storage: storage.id, accepts: storage.accepts, movements: movements)) { await load() }
        .onChange(of: storage.id) { (volumes, chosen, refusal) = (.pending, nil, nil) }
        .sheet(item: $sheet) { shown($0) }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.data], allowsMultipleSelection: true) { chosen in
            for url in (try? chosen.get()) ?? [] { session.uploads.send(url, to: storage, in: session) }
        }
        .fileDialogConfirmationLabel("Envoyer")
    }

    // What is on it

    private func contents(_ volumes: [Volume]) -> some View {
        let families = VolumeFamily.all(of: storage, holding: volumes)
        let byFamily = Dictionary(grouping: volumes) { VolumeFamily($0.kind) }
        let family = chosen.flatMap { families.contains($0) ? $0 : nil } ?? families.first { byFamily[$0] != nil } ?? families.first
        let shown = family.flatMap { byFamily[$0] } ?? []
        return Block(title: family?.title ?? "Contenu", detail: shown.isEmpty ? nil : "\(shown.count), soit \(Amount.text(shown.reduce(0) { $0 + $1.size }))") {
            if shown.isEmpty {
                EmptyLine(symbol: family?.symbol ?? "tray", text: "Rien pour l’instant")
            } else {
                LazyVStack(spacing: 2) { ForEach(shown) { row($0) } }
            }
        } actions: {
            if families.count > 1, let family {
                Segments(choices: families.map { Choice($0, $0.title) }, selection: Binding { family } set: { chosen = $0 })
            }
        }
    }

    @ViewBuilder private func row(_ volume: Volume) -> some View {
        if volume.kind == .backup {
            let backup = MachineFile.Backup(volume: volume, storage: storage)
            let machine = volume.machine.flatMap(snapshot.machine)
            BackupRow(session: session, backup: backup, machine: machine, owner: machine?.name ?? volume.machine.map { "Machine \($0), supprimée" } ?? volume.name, reload: load, restore: restoring(backup, of: machine))
        } else {
            StoredVolumeRow(session: session, snapshot: snapshot, storage: storage, volume: volume, reload: load)
        }
    }

    /// A machine that is gone comes back under its own number, unless another one has taken it since.
    private func restoring(_ backup: MachineFile.Backup, of machine: Machine?) -> (() -> Void)? {
        if let machine { return { sheet = .restore(backup, machine) } }
        guard let number = backup.volume.machine, let recipe = RestoreRecipe(backup.volume, on: storage, as: number) else { return nil }
        return { session.workshop.make(recipe, comingFrom: .storage(storage.id), in: session, followedBy: navigator) }
    }

    // What can be done with it

    private var addMenu: some View {
        AddMenu {
            if storage.accepts.contains(.installer) { Button("Installeur depuis une adresse…", systemImage: "link") { sheet = .installer } }
            if storage.accepts.contains(.containerTemplate) { Button("Modèle du catalogue…", systemImage: "books.vertical") { Task { await openCatalogue() } } }
            Button("Fichier de ce Mac…", systemImage: "arrow.up.circle") { isChoosingFile = true }
        }
    }

    private var moreMenu: some View {
        IconMenu(title: "Autres actions") {
            if storage.accepts.contains(.backup) { Button("Faire le ménage dans les sauvegardes…", systemImage: "archivebox") { sheet = .prune } }
            Button("Suspendre", systemImage: "pause") { Task { await suspend() } }
            Divider()
            Button("Retirer…", systemImage: "trash", role: .destructive) { isLeaving = true }
        }
        .popover(isPresented: $isLeaving, arrowEdge: .bottom) {
            let tenants = Set(volumes.value?.filter { VolumeFamily($0.kind) == .disks }.compactMap(\.machine).filter { snapshot.machine($0) != nil } ?? [])
            Confirmation(
                question: "Retirer \(storage.name)\u{00A0}?",
                consequence: tenants.isEmpty
                    ? "Proxmox l’oublie. Rien de ce qui est dessus n’est effacé." : "\(tenants.count) \(tenants.count == 1 ? "machine a" : "machines ont") ses disques ici et ne \(tenants.count == 1 ? "démarrera" : "démarreront") plus. Rien n’est effacé.",
                confirmation: "Retirer"
            ) { Task { await leave() } }
        }
    }

    @ViewBuilder private func shown(_ sheet: Sheet) -> some View {
        switch sheet {
        case .installer: InstallerSheet(link: session.link, host: storage.node, storages: [storage], stored: [], others: [], canBeEmpty: false) { fetch($0) }
        case .catalogue(let stock): CatalogueSheet(shelf: stock.containers, obstacle: stock.obstacle, chosen: nil) { fetch($0) }
        case .prune: PruneSheet(session: session, storage: storage) { refusal = $0 }
        case .restore(let backup, let machine): RestoreSheet(session: session, machine: machine, file: files.file(of: machine.id, on: session.id), backup: backup)
        }
    }

    private func openCatalogue() async {
        do throws(ProxmoxError) {
            let templates = try await session.link.containerTemplates(for: storage.node)
            sheet = .catalogue(SystemStock(storage.node, files: volumes.value ?? [], catalogue: .ready(templates), storages: [storage], bridge: nil))
        } catch { refusal = error.explanation }
    }

    /// What is chosen comes to this storage. What is there already stays as it is.
    private func fetch(_ offer: SystemOffer?) {
        guard case .download(let download, _) = offer?.source else { return }
        Task {
            do throws(ProxmoxError) {
                if let task = try await session.workshop.fetches.task(bringing: download, to: storage, in: session) { try await session.end(of: task) }
            } catch { refusal = error.explanation }
            await session.refresh()
        }
    }

    private func suspend() async {
        do throws(ProxmoxError) {
            let link = session.link.parts.storages
            guard let known = try await link.storageDefinitions().first(where: { $0.id == storage.name }) else { return }
            var asleep = known
            asleep.isOn = false
            try await link.change(known, to: asleep, password: nil)
            navigator.open(.server)
        } catch { refusal = error.explanation }
        await session.refresh()
    }

    private func leave() async {
        do throws(ProxmoxError) {
            try await session.link.parts.storages.removeStorage(storage.name)
            navigator.open(.server)
        } catch { refusal = error.explanation }
        await session.refresh()
    }

    // Reading

    private struct Occasion: Hashable {
        let storage: Storage.ID
        let accepts: Set<Volume.Kind>
        let movements: Set<TaskID>
    }

    /// What has brought something here or taken it away.
    private var movements: Set<TaskID> {
        Set(session.tasks.filter { ["download", "imgcopy", "imgdel", "vzdump", "prunebackups"].contains($0.kind) && !$0.isRunning && $0.id.node == storage.node }.map(\.id))
    }

    private var facts: [String] {
        [storage.usage.map { "\(Amount.text($0.used, of: $0.total)) utilisés" }, storage.usage.map { "\(Amount.text($0.free)) libres" }].compactMap(\.self)
    }

    private func load() async {
        do throws(ProxmoxError) { volumes = .ready(try await session.link.volumes(on: storage)) } catch .cancelled { return } catch { volumes = .failed(error.explanation) }
    }
}

nonisolated extension Storage {
    /// Whether something can be put there as a file.
    fileprivate var takesFiles: Bool { !accepts.isDisjoint(with: [.installer, .containerTemplate, .other("import")]) }
}

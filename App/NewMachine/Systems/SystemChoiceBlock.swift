import ProxmoxKit
import SwiftUI

/// What the machine starts from. Choosing it fills in the rest of the form.
struct SystemChoiceBlock: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let draft: NewMachine

    @State private var stock: SystemStock?
    @State private var isOpeningRest = false
    /// Found beyond the cards: it keeps its place among them while others are tried.
    @State private var found: [Machine.Kind: SystemOffer] = [:]
    /// Chosen here before everybody had answered, and by nobody since.
    @State private var isGuess = false

    var body: some View {
        Block(title: "Système") {
            if let stock, stock.host == draft.node {
                VStack(alignment: .leading, spacing: 10) {
                    cards(stock)
                    ForEach(stock.silences.sorted { $0.key < $1.key }, id: \.key) { name, reason in
                        Explanation(text: "\(name)\u{00A0}: \(reason)")
                    }
                }
                .transition(.opacity)
            } else {
                Color.clear.frame(height: SystemCard.height)
            }
        } actions: {
            Segments(choices: [Choice(.container, "Conteneur"), Choice(.virtualMachine, "Machine virtuelle")], selection: Binding { draft.kind } set: { draft.change(to: $0) })
        }
        .animation(Motion.state, value: stock?.host)
        .sheet(isPresented: $isOpeningRest) { rest }
        .task(id: Occasion(host: draft.node, movements: movements)) { await read() }
        .onChange(of: draft.kind) { settle() }
        .onChange(of: ObjectIdentifier(draft)) { settle() }
    }

    // What is shown

    @ViewBuilder private func cards(_ stock: SystemStock) -> some View {
        let shown = shown(stock)
        if draft.kind == .container, shown.isEmpty, let obstacle = stock.obstacle {
            EmptyLine(symbol: "shippingbox", text: obstacle) {
                Button("Réessayer") { Task { await read() } }.buttonStyle(.secondary)
            }
        } else {
            EvenRows(minimum: 116, maximum: 246) {
                if draft.kind == .virtualMachine, draft.source == nil {
                    SystemCard(title: "Sans installeur", picture: .symbol("square.dashed"), isSelected: true) {}
                }
                ForEach(shown) { offer in
                    SystemCard(offer, among: shown, isSelected: offer.id == draft.source?.volume) { take(offer) }
                        .help(offer.explanation)
                }
                SystemCard(title: draft.kind == .container ? "Catalogue" : "Autre installeur", picture: .symbol(draft.kind == .container ? "books.vertical" : "link"), isSelected: false) {
                    isOpeningRest = true
                }
            }
        }
    }

    private func shown(_ stock: SystemStock) -> [SystemOffer] {
        // Eight cards make a row with the one that opens the rest, or seven when names are longer.
        let places = draft.kind == .container ? 7 : draft.source == nil ? 5 : 6
        return stock[draft.kind].shown(places, with: [draft.source.map { SystemOffer($0) }, found[draft.kind]].compactMap(\.self))
    }

    @ViewBuilder private var rest: some View {
        if let stock {
            switch draft.kind {
            case .container: CatalogueSheet(shelf: stock.containers, obstacle: stock.obstacle, chosen: draft.source?.volume, choose: find)
            case .virtualMachine:
                let (stored, shown) = (stock.virtualMachines.stored, Set(shown(stock).map(\.id)))
                InstallerSheet(
                    link: session.link, host: draft.node, storages: snapshot.storages(within: draft.machine, for: .installer), stored: stored,
                    others: stored.filter { !shown.contains($0.id) }, choose: find
                )
            }
        }
    }

    private func find(_ offer: SystemOffer?) {
        if let offer { found[draft.kind] = offer }
        take(offer)
    }

    private func take(_ offer: SystemOffer?) {
        isGuess = false
        begin(with: offer)
    }

    // What is on the host

    private struct Occasion: Hashable {
        let host: Node.ID
        let movements: Set<TaskID>
    }

    /// What has brought files or taken some away.
    private var movements: Set<TaskID> {
        Set(session.tasks.filter { ["download", "imgcopy", "imgdel"].contains($0.kind) && !$0.isRunning }.map(\.id))
    }

    private func read() async {
        guard !draft.node.isEmpty else { return }
        let (link, host, offer) = (session.link, draft.node, session.offers[draft.node])
        let storages = Set([.containerTemplate, .installer].flatMap { snapshot.storages(within: draft.machine, for: $0) })
        await SystemStock.read(
            of: host, on: Array(storages),
            files: { storage throws(ProxmoxError) in try await link.volumes(on: storage) },
            catalogue: { () throws(ProxmoxError) in try await link.containerTemplates(for: host) },
            bridge: { () async throws(ProxmoxError) in
                if let offer { return offer.bridges.first?.name }
                return try await link.offer(of: host).bridges.first?.name
            }
        ) {
            stock = $0
            settle()
        }
    }

    // What is chosen

    /// Chooses when nothing is, or when what was is gone. What was to be fetched may have arrived.
    private func settle() {
        guard let stock, stock.host == draft.node else { return }
        let shelf = stock[draft.kind]
        guard draft.hasBegun, !isGuess else {
            isGuess = !stock.isWhole
            return begin(with: shelf.usual)
        }
        // A virtual machine may start from nothing: once that is chosen, it stays.
        guard let source = draft.source else { return }
        if let offer = shelf.all.first(where: { $0.id == source.volume }) {
            begin(with: offer)
        } else if case .stored = source, stock.isWhole, stock.silences.isEmpty {
            begin(with: shelf.usual)
        }
    }

    private func begin(with offer: SystemOffer?) {
        let options = options
        switch draft.kind {
        case .container:
            guard let offer else { return }
            draft.begin(with: offer.source, proposing: options.container(offer.system))
        case .virtualMachine:
            draft.begin(with: offer?.source, proposing: options.virtualMachine(offer?.system ?? KnownSystem(name: "Linux"), installer: offer?.id))
        }
    }

    private var options: StartingOptions {
        let storages = snapshot.diskStorages(for: draft.machine).filter { stock?.silences[$0.name] == nil }
        // Where its disk is already, when there is one: another system does not move it.
        let current = draft.file.configuration.disks.first { $0.use == .data }?.storage
        return StartingOptions(
            storage: storages.first { $0.name == current } ?? storages.roomiest, bridge: stock?.bridge, isInCluster: snapshot.nodes.count > 1, drivers: stock?.drivers
        )
    }
}

import ProxmoxKit
import SwiftUI

/// An installer the host does not have yet, from its address, or one that has no card.
struct InstallerSheet: View {
    let link: any ServerLink
    let host: Node.ID
    /// Those that take installers.
    let storages: [Storage]
    let stored: [SystemOffer]
    /// Those of them that have no card on the page.
    let others: [SystemOffer]
    /// A machine may start from nothing. A storage has no use for that.
    let canBeEmpty: Bool
    /// `nil` for a machine that starts from nothing.
    let choose: (SystemOffer?) -> Void

    @State private var typed = ""
    /// `nil` before there is anything to ask.
    @State private var reading: Reading<RemoteFile>?
    @State private var storage: String
    @Environment(\.dismiss) private var dismiss

    init(link: any ServerLink, host: Node.ID, storages: [Storage], stored: [SystemOffer], others: [SystemOffer], canBeEmpty: Bool = true, choose: @escaping (SystemOffer?) -> Void) {
        (self.link, self.host, self.storages, self.stored, self.others, self.canBeEmpty, self.choose) = (link, host, storages, stored, others, canBeEmpty, choose)
        _storage = State(initialValue: storages.roomiest?.name ?? "")
    }

    var body: some View {
        SheetFrame(title: "Autre installeur", symbol: "opticaldisc", confirmation: "Choisir", isReady: offer != nil && lack == nil, width: 600) {
            if let offer { choose(offer) }
        } content: {
            if storages.isEmpty {
                EmptyLine(symbol: "internaldrive", text: "Aucun stockage de \(host) n’accepte d’images ISO")
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Field(title: "Adresse du fichier") {
                        CheckedEntry(title: "Adresse du fichier", text: $typed, prompt: "https://…/debian-13.6.0-amd64-netinst.iso", check: InstallerAddress.check(typed))
                            .focusedIfNew(true)
                    }
                    answer
                }
                if let offer, !offer.isStored, storages.count > 1 {
                    Field(title: "Stockage") { StorageCards(storages: storages, added: offer.size, selection: $storage) }
                }
                if typed.isEmpty, !others.isEmpty {
                    Field(title: "Sur le serveur") {
                        VStack(spacing: 0) {
                            ForEach(others) { offer in OfferLine(offer: offer, detail: offer.id.fileName, note: offer.size.map(Amount.text)) { take(offer) } }
                        }
                    }
                }
            }
        } aside: {
            if canBeEmpty {
                Button("Sans installeur") { take(nil) }
                    .buttonStyle(.quiet)
                    // Its words start where everything else does.
                    .padding(.leading, -12)
            }
        }
        .task(id: typed) { await ask() }
    }

    @ViewBuilder private var answer: some View {
        switch reading {
        case nil: EmptyView()
        case .pending: WorkStrokes(share: nil).frame(height: 56)
        case .ready:
            if let offer { FoundInstaller(offer: offer) }
            if let lack { Explanation(text: lack) }
        case .failed(let reason): Explanation(text: reason)
        }
    }

    /// As soon as the typing stops.
    private func ask() async {
        reading = nil
        guard let address = InstallerAddress(typed) else { return }
        try? await Task.sleep(for: .seconds(0.5))
        if Task.isCancelled { return }
        withAnimation(Motion.layout) { reading = .pending }
        let answer = await address.read { [link, host] url throws(ProxmoxError) in try await link.remoteFile(at: url, seenFrom: host) }
        if !Task.isCancelled { withAnimation(Motion.layout) { reading = answer } }
    }

    private var place: Storage? { storages.first { $0.name == storage } }

    /// The one the server has already, wherever it is, rather than a second one.
    private var offer: SystemOffer? {
        guard let file = reading?.value, let place else { return nil }
        return stored.first { $0.id.fileName == file.name } ?? SystemOffer(file, to: place)
    }

    private var lack: String? {
        guard let offer, !offer.isStored, let size = offer.size, let free = place?.usage?.free, free < size else { return nil }
        return "Il manque \(Amount.text(size - free)) sur \(storage)"
    }

    private func take(_ offer: SystemOffer?) {
        dismiss()
        choose(offer)
    }
}

/// What is at the address.
private struct FoundInstaller: View {
    let offer: SystemOffer

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: offer.symbol, tint: Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.system.title).font(.label).foregroundStyle(Theme.ink)
                if offer.id.fileName != offer.system.title { Text(offer.id.fileName).font(.small).foregroundStyle(Theme.secondary) }
            }
            .truncationMode(.middle)
            Spacer(minLength: 12)
            Text(offer.isStored ? "Déjà sur le serveur" : offer.size.map(Amount.text) ?? "Taille inconnue")
                .font(.label)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .fixedSize()
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(Theme.control, in: .rect(cornerRadius: Radius.tile))
        .accessibilityElement(children: .combine)
    }
}

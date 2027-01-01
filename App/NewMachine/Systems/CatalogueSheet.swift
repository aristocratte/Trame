import SwiftUI

/// Everything a container can start from: plain systems, and applications ready to use. One press chooses and closes.
struct CatalogueSheet: View {
    let shelf: SystemShelf
    /// Why there is nothing to fetch.
    let obstacle: String?
    /// Where the one in use is.
    let chosen: String?
    let choose: (SystemOffer) -> Void

    private nonisolated enum Part: Hashable, Sendable {
        case systems, applications
    }

    @State private var query = ""
    @State private var part = Part.systems
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let systems = offers(in: .systems), applications = offers(in: .applications)
        // Whatever is typed is looked for everywhere: nobody has to know on which side it is.
        let part = part == .systems && systems.isEmpty && !applications.isEmpty ? .applications : part == .applications && applications.isEmpty && !systems.isEmpty ? .systems : part
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "books.vertical", side: 34)
                Text("Catalogue")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Segments(choices: [Choice(.systems, "Systèmes"), Choice(.applications, "Applications")], selection: Binding { part } set: { self.part = $0 })
                IconButton(symbol: "xmark", title: "Fermer", isFilled: false) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)
            TextEntry(title: "Rechercher dans le catalogue", text: $query, prompt: "Debian, WordPress, wiki, VPN…")
                .focusedIfNew(true)
                .onSubmit { if isSearching, let first = (part == .systems ? systems : applications).first { take(first) } }
                .padding(.horizontal, 20)
            if let obstacle { Explanation(text: obstacle).padding(.horizontal, 20).padding(.top, 14) }
            ScrollView {
                Group {
                    if systems.isEmpty, applications.isEmpty {
                        if isSearching { EmptyLine(symbol: "magnifyingglass", text: "Rien de ce nom dans le catalogue") }
                    } else if part == .systems {
                        SystemVersions(offers: systems, chosen: chosen, first: isSearching ? systems.first?.id : nil, choose: take)
                    } else {
                        ApplicationList(offers: applications, isGrouped: !isSearching, chosen: chosen, first: isSearching ? applications.first?.id : nil, choose: take)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            // All the systems of the catalogue at once.
            .frame(height: 496)
        }
        .frame(width: 660)
        .background(Theme.block)
        .presentationBackground(Theme.block)
    }

    private func offers(in part: Part) -> [SystemOffer] {
        let offers = shelf.all.filter { ($0.system.application != nil) == (part == .applications) }
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            // What the server has is told apart where it is: the best known always come in the same order.
            return offers.sorted { (Distribution.rank(of: $0.system.name), $0.system.name) < (Distribution.rank(of: $1.system.name), $1.system.name) }
        }
        return offers.ranked { SearchMatch(query, in: $0.text) }.map(\.element)
    }

    private func take(_ offer: SystemOffer) {
        dismiss()
        choose(offer)
    }
}

extension SystemOffer {
    /// What it is found by.
    fileprivate var text: SearchText {
        // An application is first what it is for, then one of a kind.
        SearchText(title: system.title, name: system.application?.purpose ?? "", keywords: "\(system.application?.use.title ?? "") \(words)")
    }
}

/// One line for each system, with its versions to press.
private struct SystemVersions: View {
    let offers: [SystemOffer]
    let chosen: String?
    /// What Return would choose.
    let first: String?
    let choose: (SystemOffer) -> Void

    private struct Line: Identifiable {
        let name: String
        let offers: [SystemOffer]
        var id: String { name }
    }

    private var lines: [Line] {
        // In the order they come: the best known first, or the best match.
        var lines: [Line] = []
        for offer in offers where !lines.contains(where: { $0.name == offer.system.name }) {
            lines.append(Line(name: offer.system.name, offers: offers.filter { $0.system.name == offer.system.name }.sorted { KnownSystem.areInOrder($1.system, $0.system) }))
        }
        return lines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(lines) { line in
                HStack(alignment: .top, spacing: 12) {
                    Text(line.name)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(width: 132, height: 32, alignment: .leading)
                    FlowRow(spacing: 6) {
                        ForEach(line.offers) { offer in
                            VersionButton(
                                text: text(of: offer, in: line), isToFetch: !offer.isStored, isSelected: offer.id == chosen, isFirst: offer.id == first
                            ) { choose(offer) }
                                .help(offer.explanation)
                                .accessibilityLabel(offer.system.title)
                                .accessibilityValue(offer.isStored ? "Sur le serveur" : "À télécharger")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func text(of offer: SystemOffer, in line: Line) -> String {
        let system = offer.system
        guard let version = system.version else { return system.month ?? system.edition ?? "Choisir" }
        guard let nuance = system.nuance(among: line.offers.map(\.system)) else { return version }
        // `13.6` says it all, `Bureau` does not.
        return nuance.hasPrefix(version) ? nuance : "\(version) \(nuance)"
    }
}

/// `13`, with an arrow when it is still to be fetched.
private struct VersionButton: View {
    let text: String
    let isToFetch: Bool
    let isSelected: Bool
    let isFirst: Bool
    let press: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: press) {
            HStack(spacing: 6) {
                Text(text)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Theme.accent : Theme.ink)
                if isToFetch {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(isHovered || isFirst ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Applications by what they are for, each on one line.
private struct ApplicationList: View {
    let offers: [SystemOffer]
    /// Otherwise the best match comes first.
    let isGrouped: Bool
    let chosen: String?
    let first: String?
    let choose: (SystemOffer) -> Void

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if isGrouped {
                let groups = groups
                ForEach(groups, id: \.title) { group in
                    Text(group.title)
                        .font(.label)
                        .foregroundStyle(Theme.secondary)
                        .frame(height: 28)
                        .padding(.top, group.title == groups.first?.title ? 0 : 14)
                    ForEach(group.offers) { line($0, note: nil) }
                }
            } else {
                ForEach(offers) { line($0, note: $0.isStored ? "Sur le serveur" : nil) }
            }
        }
    }

    /// Those the server has already come first.
    private var groups: [(title: String, offers: [SystemOffer])] {
        let sorted = offers.sorted { $0.system.title.localizedStandardCompare($1.system.title) == .orderedAscending }
        let groups = [("Sur le serveur", sorted.filter(\.isStored))] + Application.Use.allCases.map { use in
            (use.title, sorted.filter { !$0.isStored && $0.system.application?.use == use })
        }
        return groups.filter { !$0.1.isEmpty }
    }

    private func line(_ offer: SystemOffer, note: String?) -> some View {
        OfferLine(offer: offer, detail: offer.system.application?.purpose ?? offer.words, note: note, isSelected: offer.id == chosen, isFirst: offer.id == first) {
            choose(offer)
        }
    }
}

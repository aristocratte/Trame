import ProxmoxKit
import SwiftUI

/// The packages that can be updated, by whoever makes them. A long list only shows its beginning until the rest is wanted.
struct UpdateList: View {
    let desk: UpdatesDesk
    let families: [UpdateFamily]

    @State private var text = ""
    @State private var opened: UpdateFamily.ID?
    /// The makers whose list is shown to its end.
    @State private var whole: Set<String> = []

    private static let few = 8

    var body: some View {
        let shown = families.filter { $0.matches(text) }
        Block(title: "Paquets", detail: String(shown.reduce(0) { $0 + $1.packages.count })) {
            if shown.isEmpty {
                EmptyLine(symbol: "shippingbox", text: text.isEmpty ? "Aucun paquet" : "Aucun paquet ne s’appelle ainsi")
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(makers(of: shown), id: \.name) { maker in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(maker.name.isEmpty ? "Autres" : maker.name).font(.label).foregroundStyle(Theme.secondary)
                            rows(maker.families, of: maker.name)
                        }
                    }
                }
            }
        } actions: {
            TextEntry(title: "Chercher un paquet", text: $text, prompt: "Chercher").frame(width: 200)
        }
    }

    @ViewBuilder private func rows(_ families: [UpdateFamily], of maker: String) -> some View {
        let isWhole = whole.contains(maker) || !text.isEmpty || families.count <= Self.few + 1
        LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(isWhole ? families[...] : families.prefix(Self.few)) { family in
                UpdateRow(family: family, changelog: desk.changelogs[family.lead], isOpen: opened == family.id) {
                    withAnimation(Motion.layout) { opened = opened == family.id ? nil : family.id }
                }
                .task(id: opened) { if opened == family.id, desk.changelogs[family.lead]?.value == nil { await desk.readChangelog(of: family) } }
            }
        }
        if !isWhole {
            Button("Voir les \(families.count - Self.few) autres") { withAnimation(Motion.layout) { _ = whole.insert(maker) } }
                .buttonStyle(.quiet)
                .padding(.leading, -12)
        }
    }

    /// Proxmox, then the largest.
    private func makers(of families: [UpdateFamily]) -> [(name: String, families: [UpdateFamily])] {
        Dictionary(grouping: families, by: \.lead.origin).map { (name: $0.key, families: $0.value) }
            .sorted { ($0.name == "Proxmox" ? 0 : 1, -$0.families.count, $0.name) < ($1.name == "Proxmox" ? 0 : 1, -$1.families.count, $1.name) }
    }
}

nonisolated extension UpdateFamily {
    fileprivate func matches(_ text: String) -> Bool {
        text.isEmpty || words.title.localizedStandardContains(text) || packages.contains { $0.name.localizedStandardContains(text) || $0.summary.localizedStandardContains(text) }
    }
}

private struct UpdateRow: View {
    let family: UpdateFamily
    let changelog: Reading<Changelog>?
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        let flaws = changelog?.value?.flaws.count ?? 0
        VStack(alignment: .leading, spacing: 4) {
            ListRow(symbol: family.words.symbol, tint: flaws > 0 ? Theme.danger : nil, title: family.words.title, detail: family.detail) {
                if flaws > 0 { Text(flaws == 1 ? "1 faille" : "\(flaws) failles").font(.label).foregroundStyle(Theme.danger).fixedSize() }
                Text(family.step).font(.small).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle).frame(width: 260, alignment: .trailing)
                    .help(family.step)
                IconButton(symbol: isOpen ? "chevron.up" : "chevron.down", title: isOpen ? "Replier" : "Ce qui change", isFilled: false, action: toggle)
            }
            if isOpen { ChangelogView(reading: changelog ?? .pending).transition(.opacity) }
        }
    }
}

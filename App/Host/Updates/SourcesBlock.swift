import ProxmoxKit
import SwiftUI

/// Where the packages come from. A source is switched on and off in place.
struct SourcesBlock: View {
    let desk: UpdatesDesk

    var body: some View {
        ReadingView(reading: desk.sources) { sources in
            Block(title: "Sources", detail: String(sources.sources.count { $0.isOn })) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(sources.unreadable) { file in Explanation(text: "\(file.path)\u{00A0}: \(file.reason)").padding(.vertical, 6) }
                    ForEach(sources.sources) { row($0, among: sources) }
                    if !sources.skipped.isEmpty {
                        Text(sources.skipped.count == 1 ? "1 fichier ignoré à cause de son nom" : "\(sources.skipped.count) fichiers ignorés à cause de leur nom")
                            .font(.small)
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 8)
                            .help(sources.skipped.joined(separator: "\n"))
                    }
                }
            } actions: {
                let missing = sources.offers.filter { $0.isOn == nil }
                if !missing.isEmpty {
                    AddMenu {
                        ForEach(missing) { offer in
                            CommandItem(title: offer.title, symbol: offer.isCeph ? "circle.hexagongrid" : "server.rack") {
                                desk.ask { link, node throws(ProxmoxError) in try await link.add(offer, to: node) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func row(_ source: PackageSource, among known: PackageSources) -> some View {
        let isFine = source.warnings.isEmpty
        return ListRow(
            symbol: isFine ? "tray.and.arrow.down" : "exclamationmark.triangle", tint: !source.isOn ? nil : isFine ? Theme.good : Theme.warning, title: source.title,
            detail: isFine ? source.detail : source.warnings.joined(separator: ". ")
        ) {
            Switch(title: source.title, isOn: Binding { source.isOn } set: { isOn in desk.ask { link, node throws(ProxmoxError) in try await link.turn(source, on: isOn, of: node, among: known) } })
        }
        .help("\(source.file)\n\(source.detail)")
    }
}

/// Said first when it is so: nothing else works until it is settled.
struct SourceTroubleBlock: View {
    let desk: UpdatesDesk
    let trouble: SourceTrouble

    var body: some View {
        Block(title: "À régler") {
            ListRow(symbol: "lock", tint: Theme.warning, title: words.title, detail: words.detail) {
                Button(words.remedy) { settle() }.buttonStyle(.primary)
            }
        }
    }

    private var words: (title: String, detail: String, remedy: String) {
        switch trouble {
        case .subscriptionMissing: ("Une source demande un abonnement", "Sans lui, toutes les recherches échouent", "Passer à la source sans abonnement")
        case .noProxmox: ("Aucune source de Proxmox n’est allumée", "Seul Debian est encore mis à jour", "Ajouter la source sans abonnement")
        }
    }

    private func settle() {
        desk.ask { [trouble] link, node throws(ProxmoxError) in
            switch trouble {
            case .subscriptionMissing: try await link.leaveSubscriptionSources(of: node)
            case .noProxmox: try await link.add(SourceOffer(handle: "enterprise", isOn: nil).free, to: node)
            }
        }
    }
}

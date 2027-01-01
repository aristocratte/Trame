import ProxmoxKit
import SwiftUI

/// The three things worth knowing about the updates. Pressing one only leaves the packages it is about.
struct UpdateFigures: View {
    let news: UpdateNews
    let lastSearch: Date?
    let inspection: UpdatesDesk.Inspection
    @Binding var subject: UpdateNews.Subject

    var body: some View {
        HStack(spacing: Spacing.block) {
            let packages = news.families.reduce(0) { $0 + $1.packages.count }
            figure(.all, "Mises à jour", "arrow.down.circle", packages == 0 ? "Aucune" : String(packages), lastSearch.map { "Dernière recherche \($0.ago)" } ?? "Jamais recherchées", color: packages == 0 ? Theme.good : Theme.accent)
            figure(.flaws, "Failles corrigées", "lock.shield", flaws.value, flaws.note, share: share, color: inspection != .over ? Theme.accent : news.flawCount == 0 ? Theme.good : Theme.danger)
            figure(.restart, "Redémarrage", "arrow.clockwise", restart.value, restart.note, color: news.restart == .needless ? Theme.good : Theme.warning)
        }
    }

    private func figure(_ subject: UpdateNews.Subject, _ title: String, _ symbol: String, _ value: String, _ note: String, share: Double? = nil, color: Color) -> some View {
        KeyFigure(title: title, symbol: symbol, value: value, note: note, share: share, color: color, isSelected: self.subject == subject) {
            withAnimation(Motion.layout) { self.subject = subject }
        }
    }

    private var share: Double? { if case .under(let share) = inspection { share } else { nil } }

    private var flaws: (value: String, note: String) {
        let names = news.flawed.map(\.words.title).uniqued
        if !names.isEmpty { return (String(news.flawCount), names.count > 3 ? "\(names.prefix(2).joined(separator: ", ")) et \(names.count - 2) autres" : names.joined(separator: ", ")) }
        return switch inspection {
        case .under: ("…", "Lecture des changements")
        case .over: ("Aucune", "Rien d’urgent")
        case .stuck: ("Inconnues", "Les changements n’arrivent pas")
        }
    }

    private var restart: (value: String, note: String) {
        switch news.restart {
        case .needless: ("Inutile", "Le noyau ne change pas")
        case .later(let kernel): ("À prévoir", "Pour le noyau \(kernel)")
        case .awaited(let kernel): ("En attente", "Le noyau \(kernel) est installé")
        }
    }
}

nonisolated extension Sequence where Element: Hashable {
    /// Each once, where it came first.
    fileprivate var uniqued: [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}

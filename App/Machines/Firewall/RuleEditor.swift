import ProxmoxKit
import SwiftUI

/// Writes a rule. The title says it as it takes shape; what is rarely needed is added one thing at a time.
struct RuleEditor: View {
    let context: RuleContext
    let confirm: (FirewallRule) -> Void

    @State private var draft: RuleDraft
    @State private var query = ""
    @State private var extras: Set<Extra>

    enum Extra: CaseIterable {
        case otherPlace, sourcePorts, card, log, comment
    }

    init(_ draft: RuleDraft, context: RuleContext, confirm: @escaping (FirewallRule) -> Void) {
        (self.context, self.confirm) = (context, confirm)
        _draft = State(initialValue: draft)
        _extras = State(initialValue: Set(Extra.allCases.filter { !$0.isEmpty(in: draft) }))
    }

    var body: some View {
        let sketch = draft.sketch
        SheetFrame(
            title: draft.matter == .group && draft.group.isEmpty ? "Insérer un groupe de sécurité" : RuleSentence(sketch).text,
            symbol: sketch.direction.symbol, confirmation: draft.place == nil ? "Ajouter" : "Enregistrer",
            // Return belongs to the search as long as it is in use.
            isReady: draft.rule != nil && query.isEmpty
        ) {
            if let rule = draft.rule { confirm(rule) }
        } content: {
            answers
        }
        .animation(Motion.layout, value: draft.matter)
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 20) {
            if draft.matter == .group {
                VStack(spacing: 8) {
                    ForEach(context.groups ?? []) { group in
                        ChoiceLine(title: group.name, detail: group.summary, isSelected: draft.group == group.name) { draft.group = group.name }
                    }
                }
            } else {
                HStack {
                    Segments(choices: verdicts.map { Choice($0, $0.verb) }, selection: $draft.verdict).help(Verdict.help)
                    Spacer()
                    Segments(choices: directions.map { Choice($0, $0.title) }, selection: Binding { draft.direction } set: { draft.turn($0) })
                }
                ServicePicker(services: context.services, draft: $draft, query: $query)
                if draft.matter == .ownPorts { OwnPorts(draft: $draft).transition(.opacity) }
                place(isMain: true)
            }
            ForEach(Extra.allCases.filter { extras.contains($0) && isOffered($0) }, id: \.self) { extra in
                editor(of: extra).transition(.opacity)
            }
            let missing = Extra.allCases.filter { !extras.contains($0) && isOffered($0) }
            if !missing.isEmpty {
                FlowRow(spacing: 6) {
                    ForEach(missing, id: \.self) { extra in
                        ChipButton(symbol: "plus", title: extra.title(in: draft), isSelected: false) {
                            withAnimation(Motion.layout) { _ = extras.insert(extra) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var directions: [FirewallRule.Direction] {
        [.incoming, .outgoing] + (context.canForward || draft.direction == .forwarded ? [.forwarded] : [])
    }

    /// What is only handed on is dropped without a word, or goes on.
    private var verdicts: [Verdict] { draft.direction == .forwarded ? [.accept, .ignore] : Verdict.allCases }

    private func isOffered(_ extra: Extra) -> Bool {
        switch extra {
        case .otherPlace, .log: draft.matter != .group
        case .sourcePorts: draft.hasPorts
        // With one card, a rule for that card is a rule for all of them.
        case .card: context.cards.count > 1 || !draft.card.isEmpty
        case .comment: true
        }
    }

    @ViewBuilder private func editor(of extra: Extra) -> some View {
        switch extra {
        case .otherPlace:
            place(isMain: false)
        case .sourcePorts:
            row(extra) {
                CheckedEntry(
                    title: "Port d’origine", text: $draft.sourcePorts, prompt: "Tous",
                    fault: Fault.found { () throws(Fault) in _ = try PortText.checked(draft.sourcePorts) }
                )
                .focusedIfNew(draft.sourcePorts.isEmpty)
            }
        case .card:
            row(extra) {
                PickerField(title: "Carte réseau", selection: $draft.card, choices: [Choice("", "Toutes")] + context.cards)
            }
        case .log:
            row(extra) { PickerField(title: "Journal", selection: $draft.log, choices: [Choice("", "Non")] + LogLevel.choices) }
        case .comment:
            row(extra) { TextEntry(title: "Commentaire", text: $draft.comment).focusedIfNew(draft.comment.isEmpty) }
        }
    }

    /// The one that matters most is where it comes from when it comes in, and where it goes when it goes out.
    private func place(isMain: Bool) -> some View {
        let isSource = (draft.direction != .outgoing) == isMain
        return PlacePicker(
            title: isSource ? "Depuis" : "Vers", text: isSource ? $draft.source : $draft.destination, context: context,
            remove: isMain ? nil : { leave(.otherPlace) }
        )
        .id(isSource)
    }

    private func row(_ extra: Extra, @ViewBuilder control: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(extra.title(in: draft))
                .font(.label)
                .foregroundStyle(Theme.secondary)
                .frame(height: 30)
            Spacer(minLength: 12)
            control().frame(width: 300)
            IconButton(symbol: "xmark", title: "Enlever", isFilled: false) { leave(extra) }
        }
    }

    private func leave(_ extra: Extra) {
        withAnimation(Motion.layout) {
            extra.clear(in: &draft)
            extras.remove(extra)
        }
    }
}

extension RuleEditor.Extra {
    fileprivate func title(in draft: RuleDraft) -> String {
        switch self {
        case .otherPlace: draft.direction == .outgoing ? "Depuis une adresse" : "Vers une adresse"
        case .sourcePorts: "Port d’origine"
        case .card: "Carte réseau"
        case .log: "Journal"
        case .comment: "Commentaire"
        }
    }

    fileprivate func isEmpty(in draft: RuleDraft) -> Bool {
        var cleared = draft
        clear(in: &cleared)
        return cleared == draft
    }

    fileprivate func clear(in draft: inout RuleDraft) {
        switch self {
        case .otherPlace: if draft.direction == .outgoing { draft.source = nil } else { draft.destination = nil }
        case .sourcePorts: draft.sourcePorts = ""
        case .card: draft.card = ""
        case .log: draft.log = ""
        case .comment: draft.comment = ""
        }
    }
}

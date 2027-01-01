import SwiftUI

/// The type of processor a machine believes it has: the three that suit almost everybody, and the way to all the others.
struct ProcessorTypeCards: View {
    /// Everything the host can imitate.
    let models: [String]
    @Binding var selection: String
    @State private var isListing = false

    private struct Usual: Identifiable {
        let name: String
        let title: String
        let level: Int
        let explanation: String

        var id: String { name }
    }

    private static let usual = [
        Usual(name: "host", title: "Celui de l’hôte", level: 4, explanation: "Le plus rapide. Ne migre à chaud que vers un hôte au même processeur."),
        Usual(name: "x86-64-v3", title: "Récent", level: 3, explanation: "Tourne sur tout hôte Intel depuis 2013 (Haswell), AMD depuis 2017 (EPYC, Ryzen)."),
        Usual(name: "x86-64-v2-AES", title: "Compatible", level: 2, explanation: "Tourne sur tout hôte Intel depuis 2010 (Westmere), AMD depuis 2011."),
    ]

    var body: some View {
        // All of them until the host has said what it knows.
        let usual = Self.usual.filter { models.isEmpty || models.contains($0.name) }
        let isUsual = usual.contains { $0.name == selection }
        HStack(spacing: 10) {
            ForEach(usual) { model in
                ChoiceCard(title: model.title, detail: model.name, isSelected: model.name == selection) { selection = model.name } picture: {
                    ProcessorPicture(content: .level(model.level), isChosen: model.name == selection)
                }
                .help(model.explanation)
            }
            ChoiceCard(title: "Autre modèle", detail: isUsual ? "Intel, AMD, kvm64" : selection, isSelected: !isUsual) { isListing = true } picture: {
                ProcessorPicture(content: .list, isChosen: !isUsual)
            }
            .popover(isPresented: $isListing, arrowEdge: .bottom) {
                ProcessorModelList(models: models, selection: selection) { name in
                    selection = name
                    isListing = false
                }
            }
        }
    }
}

private struct ProcessorModelList: View {
    let models: [String]
    let selection: String
    let select: (String) -> Void
    @State private var search = ""

    var body: some View {
        let groups = ProcessorModel.grouped(models.filter { search.isEmpty || $0.localizedStandardContains(search) })
        VStack(spacing: 8) {
            TextEntry(title: "Rechercher un modèle", text: $search, prompt: "Rechercher")
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(groups, id: \.family) { group in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(group.family.title)
                                .font(.small)
                                .foregroundStyle(Theme.secondary)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                            ForEach(group.models) { model in
                                ModelRow(model: model, isSelected: model.name == selection) { select(model.name) }
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            .overlay { if groups.isEmpty { Text("Aucun modèle").font(.text).foregroundStyle(Theme.secondary) } }
        }
        .lineLimit(1)
        .padding(10)
        .frame(width: 290, height: 380)
    }
}

private struct ModelRow: View {
    let model: ProcessorModel
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 8) {
                Text(model.name)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 8)
                if let year = model.year {
                    Text(String(year))
                        .font(.small)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isHovered ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

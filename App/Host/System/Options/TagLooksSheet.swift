import ProxmoxKit
import SwiftUI

/// How the web interface draws the tags of machines, and who may put them.
struct TagLooksSheet: View {
    /// Those that are on a machine.
    private let names: [String]
    private let save: (ServerOptions) -> Void
    @State private var options: ServerOptions
    /// Apart from the options, which have no place for a tag whose name is being typed.
    @State private var colors: [ServerOptions.TagColor]

    init(options: ServerOptions, known: [String], save: @escaping (ServerOptions) -> Void) {
        (names, self.save) = (Set(known).sorted(), save)
        _options = State(initialValue: options)
        _colors = State(initialValue: options.tagColors)
    }

    var body: some View {
        SheetFrame(title: "Étiquettes", symbol: "tag", confirmation: "Enregistrer", isReady: isReady, width: 600) {
            options.tagColors = colors
            save(options)
        } content: {
            Field(title: "Dans la liste des machines") {
                ChoiceGrid(minimum: 124) {
                    ForEach(ServerOptions.TagShape.allCases, id: \.self) { shape in
                        ChoiceCard(title: shape.title, isSelected: options.tagShape == shape) { options.tagShape = shape } picture: { TagShapePicture(shape: shape) }
                    }
                }
            }
            Field(title: "Couleurs") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(colors.indices, id: \.self) { colorRow($0) }
                    Menu {
                        ForEach(uncoloured, id: \.self) { name in Button(name) { add(name) } }
                        if !uncoloured.isEmpty { Divider() }
                        Button("Une autre…") { add("") }
                    } label: { Label("Ajouter", systemImage: "plus") }
                        .menuStyle(.button)
                        .buttonStyle(.secondary)
                        .menuIndicator(.hidden)
                        .fixedSize()
                }
            }
            AdvancedFold {
                AnswerRow(title: "Ranger par ordre alphabétique", symbol: "textformat.abc") { Switch(title: "Ranger par ordre alphabétique", isOn: $options.sortsTags) }
                AnswerRow(title: "Distinguer majuscules et minuscules", symbol: "textformat") { Switch(title: "Distinguer majuscules et minuscules", isOn: $options.tellsTagCase) }
                AnswerRow(title: "Permises à qui n’administre pas le serveur", symbol: "person") {
                    PickerField(title: "Permises à qui n’administre pas le serveur", selection: $options.tagFreedom, choices: ServerOptions.TagFreedom.allCases.map { Choice($0, $0.title) }).frame(width: 176)
                }
                if options.tagFreedom == .list || options.tagFreedom == .existing { Field(title: "La liste") { TagEditor(tags: $options.allowedTags, known: names, writeNote: nil) } }
                Field(title: "Réservées à qui administre le serveur") { TagEditor(tags: $options.reservedTags, known: names, writeNote: nil) }
            }
        }
    }

    private var uncoloured: [String] { names.filter { name in !colors.contains { $0.tag == name } } }
    private func add(_ name: String) { withAnimation(Motion.layout) { colors.append(.init(tag: name, ground: "f2682a")) } }

    private func colorRow(_ index: Int) -> some View {
        HStack(spacing: 8) {
            CheckedEntry(title: "Étiquette", text: $colors[index].tag, prompt: "web", check: TagName.check(colors[index].tag))
            ColorPicker("Couleur de \(colors[index].tag)", selection: Binding { colors[index].surface } set: { colors[index].ground = $0.hex }, supportsOpacity: false).labelsHidden()
            TagChip(color: colors[index]).frame(width: 130, alignment: .leading)
            IconButton(symbol: "trash", title: "Retirer cette couleur", isFilled: false) { withAnimation(Motion.layout) { _ = colors.remove(at: index) } }
        }
    }

    private var isReady: Bool { colors.allSatisfy { TagName.isValid($0.tag) } && Set(colors.map(\.tag)).count == colors.count }
}

/// A machine and its tags, as the web interface would list them.
private struct TagShapePicture: View {
    let shape: ServerOptions.TagShape

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(Theme.muted).frame(width: 34, height: 5)
            ForEach([Metric.processor.color, Metric.memory.color], id: \.self) { color in
                switch shape {
                case .circle: Circle().fill(color).frame(width: 9, height: 9)
                case .dense: Capsule().fill(color).frame(width: 4, height: 13)
                case .full: RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 22, height: 13)
                case .none: EmptyView()
                }
            }
        }
    }
}

extension Color {
    /// `f2682a`
    fileprivate var hex: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return [color.redComponent, color.greenComponent, color.blueComponent].map { String(format: "%02x", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
    }
}

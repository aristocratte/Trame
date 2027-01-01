import ProxmoxKit
import SwiftUI

/// What holds for the whole server: its consoles, its mails, the numbers and the addresses it gives, how tags look.
struct ServerOptionsBlock: View {
    let host: Host
    @State private var desk: SystemDesk<ServerOptions>
    @State private var sheet: Sheet?

    /// Each opens on what was read, or on what was typed and refused.
    private enum Sheet: Identifiable {
        case options(ServerOptions, known: ServerOptions)
        case tags(ServerOptions, known: ServerOptions)

        var id: String { switch self { case .options: "options"; case .tags: "tags" } }
    }

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: SystemDesk(host) { link, _ throws(ProxmoxError) in try await link.serverOptions() })
    }

    var body: some View {
        DeskBlock(title: "Options de Proxmox", desk: desk) { options in
            VStack(alignment: .leading, spacing: 14) {
                OptionGrid(minimum: 280) {
                    FactRow(title: "Clavier", symbol: "keyboard") { Text(options.keyboard.map { layout in KeyboardLayout.choices.first { $0.value == layout }?.title ?? layout } ?? "Celui du client") }.help("Des consoles de l’interface web")
                    FactRow(title: "Langue", symbol: "character.bubble") { Text(options.language.map { language in OptionWords.languages.first { $0.value == language }?.title ?? language } ?? "Celle du navigateur") }.help("De l’interface web")
                    FactRow(title: "Courriels", symbol: "envelope") { Text(options.sender ?? "root@\(host.id)") }.help("Leur expéditeur")
                    FactRow(title: "Proxy", symbol: "arrow.triangle.branch") { Text(options.proxy ?? "Aucun") }
                    FactRow(title: "Numéros", symbol: "number") { Text(options.numbers) }.help("Ceux des nouvelles machines")
                    FactRow(title: "Cartes", symbol: "cable.connector") { Text("\(options.cardPrefix ?? "BC:24:11")…") }.help("Le début de leur adresse MAC")
                    if !options.limits.isEmpty { FactRow(title: "Débits", symbol: "gauge.with.dots.needle.33percent") { Text(options.limits.joined(separator: ", ")) } }
                }
                if !options.tagColors.isEmpty { FlowRow { ForEach(options.tagColors) { TagChip(color: $0) } } }
            }
        } actions: { options in
            Button("Étiquettes") { sheet = .tags(options, known: options) }.buttonStyle(.secondary)
            Button("Modifier") { sheet = .options(options, known: options) }.buttonStyle(.secondary)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .options(let options, let known): ServerOptionsSheet(options: options, host: host) { typed in save(typed, over: known) { .options($0, known: $1) } }
            case .tags(let options, let known): TagLooksSheet(options: options, known: host.snapshot.machines.flatMap(\.tags)) { typed in save(typed, over: known) { .tags($0, known: $1) } }
            }
        }
    }

    private func save(_ options: ServerOptions, over known: ServerOptions, reopening: @escaping (ServerOptions, ServerOptions) -> Sheet) {
        desk.ask(correct: { sheet = reopening(options, known) }) { link, _ throws(ProxmoxError) in try await link.change(options, from: known) }
    }
}

/// A tag as the web interface draws it.
struct TagChip: View {
    let color: ServerOptions.TagColor

    var body: some View {
        Text(color.tag)
            .font(.label)
            .foregroundStyle(color.words)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(color.surface, in: .rect(cornerRadius: 6))
    }
}

nonisolated extension ServerOptions.TagColor {
    var surface: Color { Color(hex: ground) ?? Theme.control }

    /// Black or white, whichever is easier to read, unless one was chosen.
    var words: Color {
        if let ink { return Color(hex: ink) ?? Theme.ink }
        guard let value = UInt32(ground, radix: 16) else { return Theme.ink }
        let (red, green, blue) = (Double(value >> 16 & 0xFF), Double(value >> 8 & 0xFF), Double(value & 0xFF))
        return red * 0.299 + green * 0.587 + blue * 0.114 > 150 ? .black : .white
    }
}

nonisolated extension Color {
    /// `f2682a`
    init?(hex text: String) {
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(light: value, dark: value)
    }
}

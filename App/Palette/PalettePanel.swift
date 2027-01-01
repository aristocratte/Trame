import SwiftUI

/// A field, and what answers it as one types. The keyboard is enough.
struct PalettePanel: View {
    /// Before anything is typed.
    let suggestions: [PaletteSection]
    let items: [PaletteItem]
    /// Commands that cannot go through now. They are only shown to whoever asks for them, with the reason.
    let refused: [PaletteItem]
    /// The command chosen, while it waits for an answer.
    @Binding var command: MachineCommand?
    let target: CommandTarget?
    let choose: (PaletteItem) -> Void
    let close: () -> Void

    @State private var query = ""
    @State private var selection: PaletteItem.ID?
    /// Where the pointer was when it last chose something: rows also move under a pointer that rests.
    @State private var pointer = NSEvent.mouseLocation
    @FocusState private var isTyping: Bool

    private struct Row: Identifiable {
        let item: PaletteItem
        /// Shown when it is what was typed.
        var name: String?

        var id: PaletteItem.ID { item.id }
    }

    var body: some View {
        let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let results = isSearching ? results : []
        let refusals = isSearching ? refusals : []
        let rows = isSearching ? results : suggestions.flatMap(\.items).map { Row(item: $0) }
        let current = rows.first { $0.id == selection } ?? rows.first
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                TextField("Rechercher", text: $query, prompt: Text(verbatim: "Machine, réglage ou commande"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.accent)
                    .focused($isTyping)
                    .onKeyPress(.downArrow) { move(1, from: current, in: rows) }
                    .onKeyPress(.upArrow) { move(-1, from: current, in: rows) }
                    .onKeyPress(.return) {
                        if let current { choose(current.item) }
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        close()
                        return .handled
                    }
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            // Never a whole number of rows: the one that is cut says that there are more.
            UpTo(height: 427) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if isSearching {
                                ForEach(results) { row($0, isSelected: $0.id == current?.id) }
                                ForEach(refusals) { PaletteLine(item: $0, name: nil, isSelected: false).disabled(true) }
                                if results.isEmpty, refusals.isEmpty { nothing }
                            } else {
                                ForEach(suggestions) { section in
                                    heading(section.title).padding(.top, section.id == suggestions.first?.id ? 0 : 10)
                                    ForEach(section.items) { row(Row(item: $0), isSelected: $0.id == current?.id) }
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                    }
                    .scrollIndicators(.never)
                    .onChange(of: current?.id) { _, id in proxy.scrollTo(id) }
                }
            }
        }
        .frame(width: 620)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
        .clipShape(.rect(cornerRadius: Radius.block))
        .shadow(color: .black.opacity(0.35), radius: 30, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onAppear { isTyping = true }
        .onChange(of: query) { selection = nil }
    }

    private var results: [Row] {
        items.ranked { SearchMatch(query, in: $0.text) }
            .prefix(60)
            .map { Row(item: $0.element, name: $0.match.closeness == .name ? $0.element.name : nil) }
    }

    /// « mig » is enough to know what is meant, « m » is not.
    private var refusals: [PaletteItem] {
        guard query.count > 2 else { return [] }
        return refused.ranked { SearchMatch(query, in: $0.text) }.filter { $0.match.missing == 0 && $0.match.closeness <= .startOfWord }.map(\.element)
    }

    private var nothing: some View {
        Text("Aucun résultat")
            .font(.text)
            .foregroundStyle(Theme.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 10)
            .frame(height: 28)
    }

    private func row(_ row: Row, isSelected: Bool) -> some View {
        PaletteRow(item: row.item, name: row.name, isSelected: isSelected) {
            selection = row.id
            choose(row.item)
        } point: {
            guard command == nil, NSEvent.mouseLocation != pointer else { return }
            pointer = NSEvent.mouseLocation
            selection = row.id
        }
        .background {
            // The question comes out of the row it is about.
            if isSelected, let target { Color.clear.carries(out: $command, on: target, done: close) }
        }
        .id(row.id)
    }

    private func move(_ step: Int, from current: Row?, in rows: [Row]) -> KeyPress.Result {
        guard let current, let index = rows.firstIndex(where: { $0.id == current.id }) else { return .handled }
        selection = rows[(index + step + rows.count) % rows.count].id
        return .handled
    }
}

private struct PaletteRow: View {
    let item: PaletteItem
    let name: String?
    let isSelected: Bool
    let choose: () -> Void
    let point: () -> Void

    var body: some View {
        Button(action: choose) {
            PaletteLine(item: item, name: name, isSelected: isSelected)
                .background(isSelected ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control + 2))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { if $0 { point() } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// What it is, and what is worth knowing about it.
private struct PaletteLine: View {
    let item: PaletteItem
    let name: String?
    let isSelected: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(item.tint ?? (isSelected ? Theme.ink : isEnabled ? Theme.secondary : Theme.muted))
                .frame(width: 20)
            Text(item.title)
                .font(.label)
                .foregroundStyle(isEnabled ? Theme.ink : Theme.muted)
            if let name {
                Text(name)
                    .font(.text)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 12)
            if let detail = item.detail {
                Text(detail)
                    .font(.text)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 38)
        .accessibilityElement(children: .combine)
    }
}

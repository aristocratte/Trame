import SwiftUI

/// A ready-made service, found by its name, by what it is for or by its port. Or ports of one's own.
struct ServicePicker: View {
    let services: [Service]
    @Binding var draft: RuleDraft
    @Binding var query: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEntry(title: "Rechercher un service", text: $query, prompt: "Rechercher parmi \(services.count) services, par nom ou par port")
                .onSubmit { if let first = found.first { choose(.service(first.name)) } else if isOwnPort { choose(.ownPorts) } }
            if query.isEmpty { tiles } else { results }
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(offered) { service in
                ServiceTile(symbol: service.symbol, title: service.name, detail: service.ports, isSelected: draft.matter == .service(service.name)) {
                    choose(.service(service.name))
                }
            }
            ServiceTile(symbol: "slider.horizontal.3", title: "Sur mesure", detail: "Protocole et ports", isSelected: draft.matter == .ownPorts) { choose(.ownPorts) }
        }
    }

    /// The usual ones, and the one that is chosen when it is not among them.
    private var offered: [Service] {
        guard case .service(let name) = draft.matter, !Service.usual.contains(where: { $0.name == name }) else { return Service.usual }
        return Service.usual.dropLast() + [services.first { $0.name == name } ?? .named(name)]
    }

    private var found: [Service] { services.matching(query) }

    /// A number that is the port of nothing known is still a port.
    private var isOwnPort: Bool { query.contains(where: \.isNumber) && (try? PortText.checked(query)) != nil }

    private var results: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(found) { service in
                    ServiceLine(symbol: service.symbol, title: service.name, words: service.words, ports: service.ports) { choose(.service(service.name)) }
                }
                if isOwnPort {
                    ServiceLine(symbol: "slider.horizontal.3", title: "Port \(query)", words: "Sur mesure", ports: "TCP \(query)") { choose(.ownPorts) }
                } else if found.isEmpty {
                    Text("Aucun service de ce nom")
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(208, Double(max(1, found.count + (isOwnPort ? 1 : 0))) * 42 - 2))
    }

    private func choose(_ matter: RuleDraft.Matter) {
        withAnimation(Motion.layout) {
            draft.matter = matter
            if matter == .ownPorts, !query.isEmpty { (draft.transport, draft.ports) = (.tcp, query) }
            query = ""
        }
    }
}

/// A service to choose, with the ports it stands for.
struct ServiceTile: View {
    let symbol: String
    let title: String
    let detail: String
    let isSelected: Bool
    /// For several to choose: a ring alone would say that there is only one.
    var hasMark = false
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.label).foregroundStyle(Theme.ink)
                    if !detail.isEmpty { Text(detail).font(.small).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 48)
            .overlay(alignment: .trailing) {
                if hasMark, isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Theme.onAccent, Theme.accent)
                        .padding(.trailing, 10)
                        .transition(.opacity)
                }
            }
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.tile))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A result of the search.
private struct ServiceLine: View {
    let symbol: String
    let title: String
    let words: String
    let ports: String
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 22)
                Text(title).font(.label).foregroundStyle(Theme.ink)
                Text(words).font(.text).foregroundStyle(Theme.secondary)
                Spacer(minLength: 12)
                Text(ports).font(.small).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(isHovered ? Theme.controlHover : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
    }
}

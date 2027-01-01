import ProxmoxKit
import SwiftUI

/// Somewhere a rule can speak of without an address being typed.
struct KnownPlace: Identifiable {
    let symbol: String
    let title: String
    /// `nil`: anywhere.
    let text: String?

    var id: String { text ?? "" }
}

extension RuleContext {
    /// Names of the machine first, then those of the whole server.
    var places: [KnownPlace] {
        [KnownPlace(symbol: "globe", title: "Partout", text: nil)]
            + [localNetwork].compactMap(\.self).map { KnownPlace(symbol: "house", title: "Réseau local", text: $0) }
            + book.own.names(saidBy: "") + book.shared.names(saidBy: "dc/")
    }
}

extension Firewall {
    fileprivate func names(saidBy scope: String) -> [KnownPlace] {
        aliases.map { KnownPlace(symbol: "tag", title: $0.name, text: scope + $0.name) } + addressSets.map { KnownPlace(symbol: "square.stack", title: $0.name, text: "+\(scope)\($0.name)") }
    }
}

/// Where from, or where to: anywhere, the local network, a name people have given, or an address typed by hand.
struct PlacePicker: View {
    let title: String
    /// `nil`: anywhere.
    @Binding var text: String?
    let context: RuleContext
    /// For one that has been added, and can go.
    var remove: (() -> Void)?

    var body: some View {
        let current = text.map(context.book.spelled)
        let isTyped = !context.places.contains { $0.text == current }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.label).foregroundStyle(Theme.secondary)
                Spacer()
                if let remove { IconButton(symbol: "xmark", title: "Enlever", isFilled: false, action: remove) }
            }
            .frame(height: remove == nil ? nil : 24)
            FlowRow(spacing: 6) {
                ForEach(context.places) { place in
                    ChipButton(symbol: place.symbol, title: place.title, isSelected: place.text == current) { choose(place.text) }
                        .help(place.text ?? place.title)
                }
                ChipButton(symbol: "pencil", title: "Autre adresse", isSelected: isTyped) { if !isTyped { choose("") } }
            }
            if isTyped {
                CheckedEntry(
                    title: title, text: Binding { text ?? "" } set: { text = $0 }, prompt: "192.168.1.0/24, 10.0.0.1-10.0.0.9…",
                    fault: text?.isEmpty == false ? Fault.found { () throws(Fault) in _ = try AddressText.inRule(text ?? "") } : nil
                )
                .focusedIfNew(text?.isEmpty == true)
                .transition(.opacity)
            }
        }
    }

    private func choose(_ place: String?) {
        withAnimation(Motion.layout) { text = place }
    }
}

/// One of a few things to choose, or to add, with its symbol.
struct ChipButton: View {
    let symbol: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                Text(title)
                    .font(.label)
                    .foregroundStyle(isSelected || isHovered ? Theme.ink : Theme.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(isSelected || isHovered ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    /// A field somebody has just asked for is ready to be typed in.
    func focusedIfNew(_ isNew: Bool) -> some View { modifier(FocusOnArrival(isNew: isNew)) }
}

private struct FocusOnArrival: ViewModifier {
    let isNew: Bool
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .onAppear { if isNew { isFocused = true } }
    }
}

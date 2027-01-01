import ProxmoxKit
import SwiftUI

/// Where a card gets its address from, and the address itself when it is fixed.
struct CardAddressRow: View {
    let entry: OptionEntry
    let version: IPVersion
    let slot: String
    let kind: Machine.Kind
    let file: MachineFile
    /// That of the bridge, whose network the address most likely belongs to: `192.168.1.125/24`.
    var neighbour: String?

    private nonisolated enum Mode {
        case dhcp, automatic, fixed, none
    }

    /// A fixed address on its way: written once it makes sense, and not before.
    private struct Draft: Equatable {
        var address: String
        var gateway: String
        /// What the card had, and keeps until then.
        let before: CardAddress
    }

    @State private var draft: Draft?
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 4) {
            OptionRow(entry) { Segments(choices: choices, selection: Binding { mode } set: { choose($0) }) }
            if mode == .fixed {
                let shown = draft ?? written
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 8) {
                        CheckedEntry(title: "Adresse et masque", text: field(\.address), prompt: example, check: version.check(address: shown.address))
                            .focused($isTyping)
                        CheckedEntry(title: "Passerelle", text: field(\.gateway), prompt: "Passerelle", check: version.check(host: shown.gateway))
                    }
                    if isDistant(shown) {
                        Text("La passerelle est hors du réseau de cette adresse").font(.small).foregroundStyle(Theme.warning)
                    }
                }
                .padding(.leading, 42)
                .padding(.bottom, 4)
                .transition(.opacity)
            }
        }
        .preference(key: UnfinishedAddress.self, value: draft.map { address(in: $0) == nil } ?? false)
        .onChange(of: current) { _, new in
            // Not from here.
            if let draft, new != address(in: draft) ?? draft.before { self.draft = nil }
        }
        .onDrop(ofChangesIn: file) { draft = nil }
    }

    private var current: CardAddress { CardAddress(version, of: slot, of: kind, in: file.configuration) }

    private var written: Draft {
        if case .fixed(let address, let gateway) = current { Draft(address: address, gateway: gateway, before: current) } else { Draft(address: "", gateway: "", before: current) }
    }

    private var mode: Mode {
        if draft != nil { return .fixed }
        return switch current {
        case .dhcp: .dhcp
        case .automatic: .automatic
        case .fixed: .fixed
        case .none: .none
        }
    }

    private var choices: [Choice<Mode>] {
        [Choice(.dhcp, "DHCP")] + (version == .six ? [Choice(.automatic, "SLAAC")] : []) + [Choice(.fixed, "Fixe"), Choice(.none, "Aucune")]
    }

    private func choose(_ mode: Mode) {
        guard mode != self.mode else { return }
        withAnimation(Motion.layout) {
            switch mode {
            case .dhcp: write(.dhcp)
            case .automatic: write(.automatic)
            case .none: write(.none)
            case .fixed:
                // Back to the one the server knows, or an empty one to fill.
                let kept = CardAddress(version, of: slot, of: kind, in: file.kept)
                if case .fixed = kept { write(kept) } else { draft = written }
            }
        }
        // Once the field is there.
        if draft != nil { Task { isTyping = true } }
    }

    private func write(_ address: CardAddress) {
        draft = nil
        file.write(address, version, of: slot, of: kind)
    }

    private func field(_ part: WritableKeyPath<Draft, String>) -> Binding<String> {
        Binding { (draft ?? written)[keyPath: part] } set: { typed in
            // A field says its text once more when it goes away, and that must not bring it back.
            guard mode == .fixed else { return }
            var draft = draft ?? written
            draft[keyPath: part] = typed.trimmingCharacters(in: .whitespaces)
            self.draft = draft
            file.write(address(in: draft) ?? draft.before, version, of: slot, of: kind)
        }
    }

    /// `nil` as long as it cannot be sent.
    private func address(in draft: Draft) -> CardAddress? {
        guard version.check(address: draft.address) == .valid, version.check(host: draft.gateway).isAcceptable else { return nil }
        return .fixed(draft.address, gateway: draft.gateway)
    }

    /// Allowed, and nearly always a mistake.
    private func isDistant(_ draft: Draft) -> Bool {
        guard version == .four, let network = IPv4Network(draft.address), version.check(host: draft.gateway) == .valid else { return false }
        return !network.contains(draft.gateway)
    }

    /// `192.168.1.5/24` on a bridge that is `192.168.1.125/24`.
    private var example: String {
        guard version == .four else { return "2001:db8::5/64" }
        guard let neighbour, IPv4Network(neighbour) != nil, let length = neighbour.split(separator: "/").last, let start = neighbour.lastIndex(of: ".") else { return "192.168.1.5/24" }
        return "\(neighbour[...start])5/\(length)"
    }
}

/// Whether a fixed address has been chosen and not typed to its end: until then the card keeps what it had.
struct UnfinishedAddress: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() || value }
}

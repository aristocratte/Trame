import ProxmoxKit
import SwiftUI

/// What the machine is called, where it lives, and who gets into it.
struct IdentityBlock: View {
    let snapshot: ClusterSnapshot
    @Bindable var draft: NewMachine
    @FocusState.Binding var focus: DraftPlace?

    var body: some View {
        let hosts = snapshot.nodes.filter(\.isOnline)
        HStack(alignment: .top, spacing: 12) {
            Field(title: "Nom") { MachineNameEntry(name: draft.file.binding(.name(of: draft.kind))) }
                .focused($focus, equals: .name)
                .id(DraftPlace.name)
            Field(title: "Numéro") {
                CheckedEntry(title: "Numéro", text: $draft.number, check: TypingCheck(flaw: draft.number.isEmpty ? nil : Machine.numberFlaw(in: draft.number, beside: snapshot.machines)))
            }
            .frame(width: 120)
            .focused($focus, equals: .number)
            .id(DraftPlace.number)
            if hosts.count > 1 {
                Field(title: "Hôte") {
                    PickerField(title: "Hôte", selection: $draft.node, choices: hosts.map { Choice($0.id, "\($0.id)   \(Amount.text($0.freeMemory)) libres") })
                }
                .modifier(SideField())
            }
            if draft.kind == .container {
                Field(title: "Mot de passe root") { RootPasswordEntry(password: $draft.password) }
                    .modifier(SideField())
                    .focused($focus, equals: .password)
                    .id(DraftPlace.password)
                Field(title: "Clés SSH") { KeysButton(keys: $draft.keys) }.modifier(SideField())
            }
        }
        .padding(.horizontal, Spacing.inset)
        .padding(.top, 14)
        .padding(.bottom, Spacing.inset)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
    }

    /// The name takes what the others leave.
    private struct SideField: ViewModifier {
        func body(content: Content) -> some View { content.frame(minWidth: 128, maxWidth: 208) }
    }
}

/// What is typed is what is asked for, not letter for letter what the machine is called: that shows at the top of the page.
private struct MachineNameEntry: View {
    @Binding var name: String
    @State private var typing: Typing<String>?

    var body: some View {
        let text = typing.still(name)?.text ?? name
        CheckedEntry(title: "Nom", text: Binding { text } set: { type($0) }, check: MachineName.check(text))
    }

    private func type(_ text: String) {
        var typing = typing.still(name) ?? Typing(name, over: "")
        typing.type(text) { text, _ in MachineName.read(text) }
        (self.typing, name) = (typing, typing.given)
    }
}

/// Optional: a console that asks for nothing opens without it.
private struct RootPasswordEntry: View {
    @Binding var password: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEntry(title: "Mot de passe root", text: $password, prompt: "Aucun", isSecret: true)
            if isShort { Text("\(RootAccess.shortestPassword) caractères au moins").font(.small).foregroundStyle(Theme.secondary).transition(.opacity) }
        }
        .animation(Motion.state, value: isShort)
    }

    private var isShort: Bool { !password.isEmpty && password.count < RootAccess.shortestPassword }
}

/// Whose keys open the container. They are read, added and taken away over the page: most people have one, and it stays the same.
private struct KeysButton: View {
    @Binding var keys: String
    @State private var isOpen = false
    @State private var isHovered = false

    private static let entry = OptionEntry("ssh", in: "ssh-public-keys", "Clés SSH", "key.horizontal")

    var body: some View {
        let lines = KeyRing(keys).lines
        Button { isOpen = true } label: {
            HStack(spacing: 8) {
                Text(summary(of: lines))
                    .font(lines.isEmpty ? .text : .label)
                    .foregroundStyle(lines.isEmpty ? Theme.secondary : Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Image(systemName: lines.isEmpty ? "plus" : "chevron.down")
                    .font(.system(size: lines.isEmpty ? 11 : 9, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isHovered || isOpen ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            KeyList(entry: Self.entry, keys: $keys, startsAdding: keys.isEmpty).padding(18).frame(width: 480)
        }
        .accessibilityLabel("Clés SSH")
        .accessibilityValue(summary(of: lines))
    }

    /// `aris@macbook`, `aris@macbook et 2 autres`
    private func summary(of lines: [String]) -> String {
        guard let first = lines.first else { return "Aucune" }
        let name = PublicKey(first).flatMap { $0.comment.isEmpty ? nil : $0.comment } ?? "Sans nom"
        return switch lines.count {
        case 1: name
        case 2: "\(name) et 1 autre"
        default: "\(name) et \(lines.count - 1) autres"
        }
    }
}

extension Node {
    /// What it has left, in bytes. Nothing when it does not answer.
    var freeMemory: Int64 {
        if case .online(let load) = state { load.memory.free } else { 0 }
    }
}

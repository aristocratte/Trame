import ProxmoxKit
import SwiftUI

/// Sets up a storage, or changes one that is there.
struct StorageSheet: View {
    struct Subject: Identifiable {
        let id = UUID()
        /// The one that changes. `nil` for a new one.
        var known: StorageDefinition?
        /// Those that are switched off: nothing else shows them.
        var sleeping: [StorageDefinition] = []
        /// What was typed the last time, and why Proxmox did not take it.
        var draft: StorageDefinition?
        var failure: String?
    }

    let session: ServerSession
    let snapshot: ClusterSnapshot
    let subject: Subject
    /// Proxmox has not taken it: with what was typed, and why.
    let refused: (StorageDefinition, String) -> Void

    @State private var name: String
    @State private var kind: StorageKind
    @State private var storage: StorageDefinition
    @State private var password = Secret()
    @State private var found: [String] = []
    @Environment(\.dismiss) private var dismiss

    init(session: ServerSession, snapshot: ClusterSnapshot, subject: Subject, refused: @escaping (StorageDefinition, String) -> Void) {
        (self.session, self.snapshot, self.subject, self.refused) = (session, snapshot, subject, refused)
        var usual = StorageDefinition(id: "", kind: StorageKind.nfs.rawValue)
        usual.contents = StorageKind.nfs.usualContents
        let storage = subject.draft ?? subject.known ?? usual
        _storage = State(initialValue: storage)
        _name = State(initialValue: storage.id)
        _kind = State(initialValue: StorageKind(rawValue: storage.kind) ?? .dir)
    }

    var body: some View {
        SheetFrame(title: isNew ? "Nouveau stockage" : "Réglages \(name.withDe)", symbol: kind.symbol, confirmation: isNew ? "Ajouter" : "Enregistrer", isReady: isReady, width: 620) {
            send()
        } content: {
            if let failure = subject.failure { Explanation(text: failure) }
            if !subject.sleeping.isEmpty {
                Field(title: "Suspendus") {
                    ForEach(subject.sleeping) { asleep in
                        AnswerRow(title: asleep.id, symbol: StorageKind(rawValue: asleep.kind)?.symbol ?? "internaldrive") { Button("Reprendre") { wake(asleep) }.buttonStyle(.secondary) }
                    }
                }
            }
            if isNew {
                Field(title: "Genre") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                        ForEach(StorageKind.allCases, id: \.self) { kind in KindButton(kind: kind, isSelected: self.kind == kind) { choose(kind) } }
                    }
                }
                Field(title: "Nom") { CheckedEntry(title: "Nom", text: $name, prompt: "nas", check: nameCheck) }
            }
            ForEach(kind.questions.filter { !$0.isFine }) { question in
                ask(question)
                if kind.hasPassword, question.name == "username" { passwordField }
            }
            Field(title: "Ce qu’on y met") { ToggleSet(choices: kind.contents, selection: Binding { Array(storage.contents) } set: { storage.contents = Set($0) }) }
            AdvancedFold {
                ForEach(kind.questions.filter(\.isFine)) { ask($0) }
                if snapshot.nodes.count > 1 {
                    Field(title: "Serveurs qui le voient") {
                        ToggleSet(choices: snapshot.nodes.map { Choice($0.id, $0.id) }, selection: Binding { storage.nodes.isEmpty ? snapshot.nodes.map(\.id) : Array(storage.nodes) } set: { storage.nodes = $0.count == snapshot.nodes.count ? [] : Set($0) })
                    }
                    if [.dir, .lvm, .btrfs].contains(kind) {
                        AnswerRow(title: "Le même sur tous les serveurs", symbol: "arrow.triangle.2.circlepath") { Switch(title: "Le même sur tous les serveurs", isOn: $storage.isShared) }
                            .help("shared\u{00A0}: pour un dossier déjà partagé par ailleurs. Proxmox ne copie rien d’un serveur à l’autre.")
                    }
                }
                if storage.contents.contains("backup") {
                    Field(title: "Sauvegardes à garder pour chaque machine, sauf avis contraire") {
                        RetentionField(retention: Binding { storage.retention ?? Retention() } set: { storage.retention = $0.keepsAll ? nil : $0 })
                    }
                }
            }
        }
        .task(id: [kind.rawValue, storage.options["server"] ?? "", storage.options["portal"] ?? "", storage.options["vgname"] ?? "", storage.options["username"] ?? "", password.text]) { await look() }
    }

    @ViewBuilder private func ask(_ question: StorageKind.Question) -> some View {
        let text = Binding { storage.options[question.name] ?? "" } set: { storage.options[question.name] = $0 }
        Field(title: question.title) {
            if !isNew, StorageDefinition.fixed.contains(question.name) {
                Text(text.wrappedValue).font(.text).foregroundStyle(Theme.ink).textSelection(.enabled).help("Un stockage ne change pas d’endroit. Ajoutez-en un autre.")
            } else {
                TextEntry(title: question.title, text: text, prompt: question.prompt)
                if question.isFound, !found.isEmpty {
                    FlowRow(spacing: 6) { ForEach(found, id: \.self) { candidate in Button(candidate) { text.wrappedValue = candidate }.buttonStyle(.secondary) } }
                }
            }
        }
    }

    private var passwordField: some View {
        Field(title: "Mot de passe") { TextEntry(title: "Mot de passe", text: $password.text, prompt: isNew ? "" : "Inchangé", isSecret: true) }
    }

    private var isNew: Bool { subject.known == nil }

    private var nameCheck: TypingCheck {
        if name.isEmpty { return .empty }
        if snapshot.storages.contains(where: { $0.name == name }) { return .wrong("Un stockage porte déjà ce nom") }
        return name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_.-]*[A-Za-z0-9]/) != nil ? .valid : name.count == 1 ? .unfinished("Deux caractères au moins") : .wrong("Lettres, chiffres et tirets")
    }

    private var isReady: Bool {
        (!isNew || nameCheck == .valid) && kind.questions.allSatisfy { !$0.isNeeded || !(storage.options[$0.name] ?? "").isEmpty } && (!isNew || !(kind == .pbs) || !password.isEmpty)
    }

    private func choose(_ kind: StorageKind) {
        withAnimation(Motion.layout) {
            (self.kind, found) = (kind, [])
            storage.contents = kind.usualContents
            // An address goes along from one kind to another.
            storage.options = storage.options.filter { option in kind.questions.contains { $0.name == option.key } }
        }
    }

    /// What is there to choose from, once enough has been typed to ask.
    private func look() async {
        guard isNew, let query = kind.query(from: storage.options, password: password.text), (try? await Task.sleep(for: .milliseconds(600))) != nil, let node = snapshot.nodes.first?.id else { return found = [] }
        let answer = try? await session.link.parts.storages.candidates(for: kind.rawValue, query, seenFrom: node)
        if !Task.isCancelled { withAnimation(Motion.state) { found = answer ?? [] } }
    }

    private func wake(_ asleep: StorageDefinition) {
        dismiss()
        var awake = asleep
        awake.isOn = true
        Task { [awake] in
            do throws(ProxmoxError) { try await session.link.parts.storages.change(asleep, to: awake, password: nil) } catch { refused(storage, error.explanation) }
            await session.refresh()
        }
    }

    private func send() {
        let (link, secret, known) = (session.link.parts.storages, password.isEmpty ? nil : password.text, subject.known)
        var new = storage
        if known == nil {
            new = StorageDefinition(id: name, kind: kind.rawValue)
            (new.contents, new.nodes, new.isShared, new.retention, new.options) = (storage.contents, storage.nodes, storage.isShared, storage.retention, storage.options)
        }
        password.forget()
        Task { [new] in
            do throws(ProxmoxError) {
                if let known { try await link.change(known, to: new, password: secret) } else { try await link.add(new, password: secret) }
            } catch { refused(new, error.explanation) }
            await session.refresh()
        }
    }
}

private struct KindButton: View {
    let kind: StorageKind
    let isSelected: Bool
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 9) {
                Image(systemName: kind.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(isSelected ? Theme.accent : Theme.secondary).frame(width: 20)
                Text(kind.title).font(.label).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(height: 40)
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control + 2))
            .overlay { RoundedRectangle(cornerRadius: Radius.control + 2).strokeBorder(Theme.accent, lineWidth: 2).opacity(isSelected ? 1 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .help(kind.help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// On the window: whatever asks for a storage to be set up, from the sidebar or from a page.
struct StorageSetup: ViewModifier {
    let session: ServerSession
    @State private var subject: StorageSheet.Subject?
    @State private var refusal: String?

    func body(content: Content) -> some View {
        content
            .environment(\.addStorage, AddStorageAction { id in Task { await open(id) } })
            .sheet(item: $subject) { shown in
                if let snapshot = session.snapshot {
                    // What was typed comes back with the reason: a wrong address is no reason to start again.
                    StorageSheet(session: session, snapshot: snapshot, subject: shown) { subject = .init(known: shown.known, sleeping: shown.sleeping, draft: $0, failure: $1) }
                }
            }
            .alert("Impossible de lire les stockages", isPresented: Binding { refusal != nil } set: { if !$0 { refusal = nil } }) {} message: { Text(refusal ?? "") }
    }

    /// As they are now: Proxmox refuses a change to something that has moved since.
    private func open(_ id: StorageDefinition.ID?) async {
        do throws(ProxmoxError) {
            let all = try await session.link.parts.storages.storageDefinitions()
            subject = .init(known: all.first { $0.id == id }, sleeping: id == nil ? all.filter { !$0.isOn } : [])
        } catch { refusal = error.explanation }
    }
}

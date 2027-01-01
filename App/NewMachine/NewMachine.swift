import Observation
import ProxmoxKit

/// A machine being prepared. Nothing reaches the server before it is asked for as a whole.
@Observable
final class NewMachine: Identifiable {
    private(set) var kind = Machine.Kind.container
    /// The host it will live on.
    var node: Node.ID = ""
    /// As it is typed.
    var number = ""
    /// Root's, in a container.
    var password = ""
    /// Those that open a container for root, one a line, as in `.pub` files.
    var keys = ""
    var startsAfter = true

    // One for each kind: trying the other loses nothing.
    private let container = MachineFile(planning: Configuration())
    private let virtualMachine = MachineFile(planning: Configuration())
    private var beginnings: [Machine.Kind: Beginning] = [:]

    private struct Beginning {
        let source: SystemSource?
        /// The options filled in for it, to tell them from those the person has chosen.
        let proposal: Configuration
    }

    /// Its options, set on the same pages as those of a machine that exists.
    var file: MachineFile { file(of: kind) }

    private func file(of kind: Machine.Kind) -> MachineFile { kind == .container ? container : virtualMachine }

    /// `nil` when nothing has been chosen, or for a virtual machine that starts from nothing.
    var source: SystemSource? { beginnings[kind]?.source }

    /// Whether what it starts from has been chosen, if only nothing.
    var hasBegun: Bool { beginnings[kind] != nil }

    /// Whether somebody has put something of their own in it. What is filled in by itself can be filled in again.
    var isWorthKeeping: Bool {
        !password.isEmpty || [Machine.Kind.container, .virtualMachine].contains { file(of: $0).configuration != beginnings[$0]?.proposal ?? Configuration() }
    }

    /// What both kinds call the same, besides their name.
    private static let shared = ["description", "onboot", "protection", "startup", "tags"]

    var name: String { file[.name(of: kind)] }

    /// The name, and what both kinds call the same, go along.
    func change(to kind: Machine.Kind) {
        guard kind != self.kind else { return }
        let (before, after, name) = (file, file(of: kind), name)
        self.kind = kind
        after[.name(of: kind)] = name
        for option in Self.shared { after[option] = before[option] }
    }

    /// - Parameter proposal: the options that go well with this system. Those the person has changed since the last one stay as they are.
    func begin(with source: SystemSource?, proposing proposal: Configuration) {
        // What both kinds share has come along from the other one, where it was proposed too.
        let other = beginnings[kind == .container ? .virtualMachine : .container]?.proposal
        let before = beginnings[kind]?.proposal ?? Configuration(Self.shared.reduce(into: [:]) { $0[$1] = other?[$1] })
        for option in Set(before.options.keys).union(proposal.options.keys) where file[option] == before[option] { file[option] = proposal[option] }
        beginnings[kind] = Beginning(source: source, proposal: proposal)
    }

    /// As the pages of a machine take it.
    var machine: Machine {
        let options = file.configuration
        return Machine(
            id: Int(number) ?? 0, node: node, kind: kind, name: name.isEmpty ? "Nouvelle machine" : name, state: .stopped,
            limits: .init(cores: Double(options.threads(of: kind)), memory: options[.memory], disk: 0), tags: [], lock: nil
        )
    }

    /// Why it cannot be asked for yet.
    enum Lack: Hashable {
        case system, name, disk
        case number(String)
        /// See `RootAccess.shortestPassword`.
        case longerPassword
        /// Nobody could get in.
        case access
    }

    func lack(beside others: [Machine]) -> Lack? {
        if kind == .container, source == nil { return .system }
        if name.isEmpty { return .name }
        if let flaw = Machine.numberFlaw(in: number, beside: others) { return .number(flaw) }
        guard kind == .container else { return nil }
        if file["rootfs"] == nil { return .disk }
        if !password.isEmpty, password.count < RootAccess.shortestPassword { return .longerPassword }
        let opens = file[.hasConsole] && file[.consoleMode] == "shell"
        return opens || !password.isEmpty || KeyRing.read(keys) != nil ? nil : .access
    }

    /// `nil` as long as something is lacking.
    func order(beside others: [Machine]) -> MachineOrder? {
        guard lack(beside: others) == nil, let id = Int(number) else { return nil }
        let base: MachineOrder.Base
        switch kind {
        case .virtualMachine: base = .virtualMachine
        case .container:
            guard let source else { return nil }
            base = .container(template: source.volume, access: RootAccess(password: password.isEmpty ? nil : password, keys: KeyRing.read(keys) ?? []))
        }
        return MachineOrder(id: id, node: node, base: base, configuration: file.configuration, startsAfter: startsAfter)
    }
}

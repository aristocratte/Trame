import ProxmoxKit
import SwiftUI

/// The sections of the machine on show, under its name.
struct MachineSections: View {
    let subject: Place.Subject
    let kind: Machine.Kind
    let file: MachineFile
    let choose: (MachineTab) -> Void

    @Environment(Navigator.self) private var navigator

    var body: some View {
        // Of a machine that is not there yet, everything is a change.
        let marked = file.isPlan ? [] : Set(file.edited.map { MachineTab.section(of: $0, in: kind) })
        VStack(spacing: 1) {
            ForEach(Array(subject.sections.enumerated()), id: \.element) { index, tab in
                let (title, symbol) = tab.identity(in: subject)
                NavigationRow(
                    title: title, symbol: symbol, detail: count(in: tab).flatMap { $0 > 0 ? String($0) : nil }, isMarked: marked.contains(tab),
                    isSelected: navigator.tab == tab
                ) { choose(tab) }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                .help("\(title) (⌘\(index + 1))")
            }
        }
    }

    private func count(in tab: MachineTab) -> Int? {
        switch tab {
        case .snapshots: file.snapshots.value?.count
        case .backups: file.backups.value?.count
        default: nil
        }
    }
}

extension MachineTab {
    /// A machine that is not there yet has nothing to sum up: what it is made of takes that place.
    func identity(in subject: Place.Subject) -> (title: String, symbol: String) {
        subject == .newMachine && self == .summary ? ("Essentiel", "square.and.pencil") : (title, symbol)
    }

    /// Where an option is set. All that is neither a note nor on the page of the options is hardware.
    static func section(of option: String, in kind: Machine.Kind) -> MachineTab {
        if NotesBlock.entries(for: kind).contains(where: { $0.option == option }) { return .summary }
        // Not among the entries, see `BehaviourBlock`.
        let isRecent = [Setting<[String]>.environment.option, Setting<String>.entryPoint.option].contains(option)
        return isRecent || OptionsPage.entries(for: kind).contains { $0.option == option } ? .options : .hardware
    }
}

extension View {
    /// A machine that opens in the sidebar: its row, and what it holds, on one ground.
    func opened<Content: View>(_ isOpen: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 1) {
            self
            if isOpen { content().transition(.opacity) }
        }
        .padding(isOpen ? 5 : 0)
        .background(isOpen ? Theme.sidebarGroup : .clear, in: .rect(cornerRadius: Radius.control + 6))
        .padding(.vertical, isOpen ? 3 : 0)
        .clipped()
    }
}

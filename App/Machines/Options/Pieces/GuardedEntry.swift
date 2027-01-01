import ProxmoxKit
import SwiftUI

/// How a text is read before it is sent, and what to say when it cannot be.
struct TextRule {
    /// What to write for what is typed, `nil` when Proxmox would refuse it.
    let read: (String) -> String?
    let fault: String

    static let hostName = TextRule(read: TypedText.hostName, fault: "Lettres, chiffres et tirets seulement")
    static let addresses = TextRule(read: TypedText.addresses, fault: "Des adresses IP, séparées par des espaces")
    static let domains = TextRule(read: TypedText.domains, fault: "Un nom de domaine, comme lan")
    static let moment = TextRule(read: TypedText.moment, fault: "Une date, comme 2026-12-28 08:30")

    /// Empty is always right: nothing is set.
    func value(of typed: String) -> String? {
        let typed = typed.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? "" : read(typed)
    }
}

/// A field that only lets through what Proxmox would take. What is not right yet stays in the field, and the machine keeps what it had.
struct GuardedEntry: View {
    let entry: OptionEntry
    let file: MachineFile
    @Binding var text: String
    /// What the machine keeps in the meantime.
    let kept: String
    var prompt = ""
    let rule: TextRule

    /// What is in the field when that is not what is written.
    @State private var draft: String?

    var body: some View {
        CheckedEntry(
            title: entry.title, text: Binding { draft ?? text } set: { type($0) }, prompt: prompt,
            fault: draft.map { rule.value(of: $0) == nil } == true ? rule.fault : nil
        )
        .onChange(of: text) { _, new in
            // Not from here.
            if let draft, new != rule.value(of: draft) ?? kept { self.draft = nil }
        }
        .onDrop(ofChangesIn: file) { draft = nil }
    }

    private func type(_ typed: String) {
        let value = rule.value(of: typed)
        draft = value == typed ? nil : typed
        text = value ?? kept
    }
}

/// A row for a text that Proxmox is particular about.
struct GuardedRow: View {
    let entry: OptionEntry
    let setting: Setting<String>
    let file: MachineFile
    let prompt: String
    let rule: TextRule

    init(_ entry: OptionEntry, _ setting: Setting<String>, in file: MachineFile, prompt: String = "", rule: TextRule) {
        (self.entry, self.setting, self.file, self.prompt, self.rule) = (entry, setting, file, prompt, rule)
    }

    var body: some View {
        OptionRow(entry) {
            GuardedEntry(entry: entry, file: file, text: file.binding(setting), kept: file.kept[setting], prompt: prompt, rule: rule).frame(width: 172)
        }
    }
}

extension MachineFile {
    /// What the server has, whatever is being changed.
    var kept: Configuration { setup.value?.next ?? Configuration() }

    /// A disk that has been taken out and stays with the running machine until it restarts.
    func leaving(where isWanted: (Disk) -> Bool) -> Disk? {
        setup.value?.current.disks.first { isWanted($0) && self[$0.id] == nil }
    }

    /// Takes back its removal.
    func keep(_ leaving: Disk) { self[leaving.id] = setup.value?.current[leaving.id] }
}

extension View {
    /// When everything is put back at once.
    func onDrop(ofChangesIn file: MachineFile, perform forget: @escaping () -> Void) -> some View {
        onChange(of: file.discards) { forget() }
    }
}

import ProxmoxKit
import SwiftUI

/// Something that can be set: how it is called, and how it is found.
nonisolated struct OptionEntry: Identifiable, Sendable {
    /// That of its setting, `agent.enabled`.
    let id: String
    /// Where Proxmox writes it: `agent`.
    let option: String
    let title: String
    let symbol: String
    /// Other words people look for: its name in Proxmox, in English, what it is for.
    let keywords: String
    /// Whether its setting says the same in both.
    let isSame: @Sendable (Configuration, Configuration) -> Bool

    init<Value>(_ setting: Setting<Value>, _ title: String, _ symbol: String, keywords: String = "") {
        (id, option) = (setting.id, setting.option)
        isSame = { $0[setting] == $1[setting] }
        (self.title, self.symbol, self.keywords) = (title, symbol, keywords)
    }
}

nonisolated extension OptionEntry: Equatable {
    static func == (one: OptionEntry, other: OptionEntry) -> Bool { one.id == other.id }
}

/// A part of a machine's page whose settings can be searched.
protocol OptionHolder {
    static func entries(for kind: Machine.Kind) -> [OptionEntry]
}

/// One thing to set: what it is on the left, what sets it on the right.
///
/// Inside a machine's page, it shows when it has been changed and not applied, and when it waits for a restart.
struct OptionRow<Control: View>: View {
    let entry: OptionEntry
    let control: Control
    @Environment(Spotlight.self) private var spotlight: Spotlight?

    init(_ entry: OptionEntry, @ViewBuilder control: () -> Control) {
        self.entry = entry
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: entry.symbol, side: 30)
            HStack(spacing: 7) {
                Text(entry.title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                ChangeMark(entry)
            }
            Spacer(minLength: 0)
            control
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 8)
        .background(spotlight?.entry == entry.id ? Theme.accent.mix(with: Theme.block, by: 0.78) : .clear, in: .rect(cornerRadius: Radius.control + 2))
        .animation(Motion.layout, value: spotlight?.entry)
        .padding(.horizontal, -8)
        .id(entry.id)
    }
}

extension View {
    /// For an editor that is not a row: the search leads to it, and lights it up like one.
    func found(as entry: OptionEntry) -> some View { modifier(FoundEditor(entry: entry)) }
}

private struct FoundEditor: ViewModifier {
    let entry: OptionEntry
    @Environment(Spotlight.self) private var spotlight: Spotlight?

    func body(content: Content) -> some View {
        content
            .padding(8)
            .background(spotlight?.entry == entry.id ? Theme.accent.mix(with: Theme.block, by: 0.78) : .clear, in: .rect(cornerRadius: Radius.control + 2))
            .animation(Motion.layout, value: spotlight?.entry)
            .padding(-8)
            .id(entry.id)
    }
}

/// An orange dot for what has been changed and not applied, a clock for what waits for a restart.
struct ChangeMark: View {
    private let standing: (MachineFile) -> MachineFile.Standing
    @Environment(MachineFile.self) private var file: MachineFile?

    /// For an option as a whole: a disk, a card.
    init(option: String) { standing = { $0.standing(of: option) } }

    init(_ entry: OptionEntry) { standing = { $0.standing(of: entry) } }

    var body: some View {
        switch file.map(standing) {
        case .edited:
            Circle()
                .fill(Theme.accent)
                .frame(width: 6, height: 6)
                .help("Modifié, pas encore appliqué")
                .accessibilityLabel("Modifié")
        case .waiting:
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.warning)
                .help("Prendra effet au prochain démarrage")
                .accessibilityLabel("En attente d’un redémarrage")
        case .settled, nil:
            EmptyView()
        }
    }
}

/// Rows side by side when there is room for two.
struct OptionGrid<Rows: View>: View {
    var minimum = 330.0
    @ViewBuilder let rows: Rows

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 36, alignment: .leading)], alignment: .leading, spacing: 2) {
            rows
        }
    }
}

/// The option someone has just asked to see.
@Observable
final class Spotlight {
    private(set) var entry: OptionEntry.ID?

    /// Long enough to be found by the eye.
    func show(_ entry: OptionEntry.ID) async {
        self.entry = entry
        try? await Task.sleep(for: .seconds(1.8))
        if self.entry == entry { self.entry = nil }
    }
}

// The usual rows.

struct SwitchRow: View {
    let entry: OptionEntry
    @Binding var isOn: Bool

    init(_ entry: OptionEntry, isOn: Binding<Bool>) {
        self.entry = entry
        _isOn = isOn
    }

    var body: some View {
        OptionRow(entry) { Switch(title: entry.title, isOn: $isOn) }
    }
}

struct PickerRow<Value: Hashable & Sendable>: View {
    let entry: OptionEntry
    @Binding var selection: Value
    let choices: [Choice<Value>]

    init(_ entry: OptionEntry, selection: Binding<Value>, choices: [Choice<Value>]) {
        self.entry = entry
        _selection = selection
        self.choices = choices
    }

    var body: some View {
        OptionRow(entry) { PickerField(title: entry.title, selection: $selection, choices: choices).frame(width: 172) }
    }
}

struct TextRow: View {
    let entry: OptionEntry
    @Binding var text: String
    let prompt: String

    init(_ entry: OptionEntry, text: Binding<String>, prompt: String = "") {
        self.entry = entry
        _text = text
        self.prompt = prompt
    }

    var body: some View {
        OptionRow(entry) { TextEntry(title: entry.title, text: $text, prompt: prompt).frame(width: 172) }
    }
}

struct NumberRow: View {
    let entry: OptionEntry
    let field: NumberEntry

    init(_ entry: OptionEntry, value: Binding<Double?>, unit: String? = nil, range: ClosedRange<Double> = 0...1e9, prompt: String = "") {
        (self.entry, field) = (entry, NumberEntry(title: entry.title, value: value, unit: unit, range: range, prompt: prompt))
    }

    init(_ entry: OptionEntry, value: Binding<Int?>, unit: String? = nil, range: ClosedRange<Int> = 0...1_000_000_000, prompt: String = "") {
        (self.entry, field) = (entry, NumberEntry(title: entry.title, value: value, unit: unit, range: range, prompt: prompt))
    }

    var body: some View {
        OptionRow(entry) { field.frame(width: 118) }
    }
}

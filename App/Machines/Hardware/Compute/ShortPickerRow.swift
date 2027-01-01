import SwiftUI

/// A `PickerRow` for short values: in a narrow window it leaves the title its room.
struct ShortPickerRow<Value: Hashable & Sendable>: View {
    let entry: OptionEntry
    @Binding var selection: Value
    let choices: [Choice<Value>]

    init(_ entry: OptionEntry, selection: Binding<Value>, choices: [Choice<Value>]) {
        self.entry = entry
        _selection = selection
        self.choices = choices
    }

    var body: some View {
        OptionRow(entry) { PickerField(title: entry.title, selection: $selection, choices: choices).frame(width: 130) }
    }
}

import ProxmoxKit
import SwiftUI

/// A part of a machine while a sheet sets it up: its slot, and what will be written in it.
/// Nothing reaches the machine before the sheet is confirmed.
nonisolated struct PartDraft: Hashable, Sendable {
    private(set) var slot: String
    private var configuration: Configuration

    /// A part the machine does not have.
    init(slot: String, text: String? = nil) {
        self.slot = slot
        configuration = Configuration(text.map { [slot: $0] } ?? [:])
    }

    /// One it has. The configuration knows how the server wrote it: a setting that is put back is then no change.
    init(slot: String, in configuration: Configuration) {
        (self.slot, self.configuration) = (slot, configuration)
    }

    var text: String? {
        get { configuration[slot] }
        set { configuration[slot] = newValue }
    }

    subscript<Value>(setting: Setting<Value>) -> Value {
        get { configuration[setting] }
        set { configuration[setting] = newValue }
    }

    mutating func move(to slot: String) {
        let text = text
        configuration[self.slot] = nil
        self.slot = slot
        configuration[slot] = text
    }
}

extension Binding where Value == PartDraft {
    /// One setting of the part, in whatever slot it has by then: `$draft.setting { .cache(of: $0) }`.
    func setting<Content>(_ setting: @escaping (String) -> Setting<Content>) -> Binding<Content> {
        Binding<Content> { wrappedValue[setting(wrappedValue.slot)] } set: { wrappedValue[setting(wrappedValue.slot)] = $0 }
    }
}

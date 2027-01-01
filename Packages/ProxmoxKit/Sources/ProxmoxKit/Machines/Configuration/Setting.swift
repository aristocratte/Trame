/// One thing that can be set: where it is written, and what it means when it is not.
public struct Setting<Value: Hashable & Sendable>: Identifiable, Sendable {
    /// `onboot`, `agent.enabled`, `net0.bridge`.
    public let id: String
    /// The option it is written in: `agent`.
    public let option: String
    /// What Proxmox does when nothing is written.
    public let fallback: Value

    let read: @Sendable (Configuration) -> Value
    let write: @Sendable (Value, inout Configuration) -> Void
}

/// Where a value sits in the text of its option.
enum Spot {
    /// The text is the value: `cores: 4`.
    case whole
    /// Under its name, `firewall=1` in `net0`, or under another one Proxmox takes for the same thing.
    case field(String, also: [String] = [])
    /// The value the option is about, see `OptionLayout`: `host` in `cpu: host,flags=+aes`.
    case main
}

extension Setting {
    init(_ option: String, _ spot: Spot = .whole, fallback: Value, spelled spelling: Spelling<Value>) {
        self.option = option
        self.fallback = fallback

        /// The usual value is not written down, and one that says what was found keeps its spelling: nothing is left to send.
        @Sendable func text(for value: Value, found: String?) -> String? {
            let (wanted, usual) = (spelling.write(value), spelling.write(fallback))
            if wanted == found.flatMap(spelling.read).map(spelling.write) ?? usual { return found }
            return wanted == usual ? nil : wanted
        }
        func reading(_ text: @escaping @Sendable (Configuration) -> String?) -> @Sendable (Configuration) -> Value {
            { text($0).flatMap(spelling.read) ?? fallback }
        }

        switch spot {
        case .whole:
            id = option
            read = reading { $0[option] }
            write = { value, configuration in configuration[option] = text(for: value, found: configuration.found[option]) }
        case .field(let name, let others):
            let names = [name] + others
            id = "\(option).\(name)"
            read = reading { configuration in
                let fields = Fields(configuration[option] ?? "")
                return names.lazy.compactMap { fields[$0] }.first
            }
            write = { value, configuration in
                configuration.edit(option) { fields, found in
                    let name = names.first { fields[$0] != nil } ?? names.first { found[$0] != nil } ?? name
                    fields[name] = text(for: value, found: found[name])
                }
            }
        case .main:
            guard let layout = OptionLayout.of(option) else { preconditionFailure("\(option) has no main value") }
            id = "\(option).\(layout.main.first ?? "")"
            read = reading { layout.main(of: Fields($0[option] ?? "")) }
            write = { value, configuration in
                configuration.edit(option) { fields, found in
                    var text = text(for: value, found: layout.main(of: found))
                    if text == nil, case .permanent = layout.need, !found.isEmpty { text = spelling.write(value) }
                    layout.write(text, asMainOf: &fields, found: found)
                }
            }
        }
    }
}

extension Configuration {
    /// Changes the values of one option. When they say again what was found, so does its text: nothing is left to send.
    mutating func edit(_ option: String, _ change: (inout Fields, _ found: Fields) -> Void) {
        let before = Fields(found[option] ?? "")
        var fields = Fields(self[option] ?? "")
        change(&fields, before)
        if !fields.matches(before) { OptionLayout.of(option)?.settle(&fields) }
        self[option] = fields.matches(before) ? found[option] : fields.isEmpty ? nil : fields.text
    }
}

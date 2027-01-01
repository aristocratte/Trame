/// The flags a machine forces, as Proxmox writes them: `+aes`, `-pcid`. The others are as its type wants them.
nonisolated struct ForcedFlags: Equatable, Sendable {
    /// In the order they were written, those nobody here knows included.
    private(set) var flags: [Flag]

    struct Flag: Equatable, Sendable, Identifiable {
        /// `spec-ctrl`
        let name: String
        var isOn: Bool

        var id: String { name }
        /// `nil` when it was set by hand on the server, and nobody here knows it.
        var known: ProcessorFlag? { ProcessorFlag(rawValue: name) }
    }

    init(_ list: [String]) {
        flags = list.map { Flag(name: String($0.drop { $0 == "+" || $0 == "-" }), isOn: !$0.hasPrefix("-")) }
    }

    /// As Proxmox writes them.
    var list: [String] { flags.map { ($0.isOn ? "+" : "-") + $0.name } }

    /// `nil` leaves it to the type.
    subscript(name: String) -> Bool? {
        get { flags.first { $0.name == name }?.isOn }
        set {
            if let index = flags.firstIndex(where: { $0.name == name }) {
                if let newValue { flags[index].isOn = newValue } else { flags.remove(at: index) }
            } else if let newValue {
                flags.append(Flag(name: name, isOn: newValue))
            }
        }
    }

    /// Those that can still be forced, in their groups, the ones that suit the host first.
    func others(for host: String?, version: String?) -> [(group: ProcessorFlag.Group, flags: [ProcessorFlag])] {
        ProcessorFlag.Group.ordered(for: host).compactMap { group in
            let flags = ProcessorFlag.allCases.filter { $0.group == group && $0.exists(in: version) && self[$0.rawValue] == nil }
            return flags.isEmpty ? nil : (group, flags)
        }
    }
}

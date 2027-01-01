/// Options as Proxmox stores them, one text each: `cores` is `4`, `net0` is `virtio=…,bridge=vmbr0`.
///
/// Used for a machine and for its firewall. Options nobody here knows stay in it: changing one never loses another.
public struct Configuration: Sendable {
    public private(set) var options: [String: String]
    /// As they were at first. A setting put back to what it was is written as it was, or it would still look changed.
    let found: [String: String]

    public init(_ options: [String: String] = [:]) {
        self.options = options
        found = options
    }

    /// `nil` when nothing is written, and Proxmox does what it usually does.
    public subscript(option: String) -> String? {
        get { options[option] }
        set { options[option] = newValue }
    }

    /// Setting something back to what Proxmox usually does removes it, rather than writing it down.
    public subscript<Value>(setting: Setting<Value>) -> Value {
        get { setting.read(self) }
        set { setting.write(newValue, &self) }
    }

    /// The numbered options of a family, in order: `net0`, `net2`, `net10`.
    public func slots(of family: String) -> [String] {
        options.keys
            .compactMap { option in option.hasPrefix(family) ? Int(option.dropFirst(family.count)) : nil }
            .sorted()
            .map { "\(family)\($0)" }
    }

    /// The first option of a family that nothing uses: `net1`.
    public func freeSlot(of family: String, below limit: Int) -> String? {
        (0..<limit).map { "\(family)\($0)" }.first { options[$0] == nil }
    }
}

extension Configuration: Hashable {
    /// What is written counts, not what was there before.
    public static func == (one: Configuration, other: Configuration) -> Bool { one.options == other.options }

    public func hash(into hasher: inout Hasher) { hasher.combine(options) }
}

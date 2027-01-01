/// What to send so that a configuration becomes another.
///
/// Leaves out what Proxmox computes, and what it would refuse or misunderstand.
public struct ConfigurationChange: Hashable, Sendable {
    /// Options to write.
    public let values: [String: String]
    /// Options to forget.
    public let removals: Set<String>

    public init(from old: Configuration, to new: Configuration) {
        let new = new.acceptable(after: old)
        values = new.options.filter { option, text in old[option] != text && !Self.kept.contains(option) && !Self.isOnlyForgotten(option) }
        removals = Set(old.options.keys.filter { new[$0] == nil && !Self.kept.contains($0) })
    }

    public var options: Set<String> { removals.union(values.keys) }

    public var isEmpty: Bool { values.isEmpty && removals.isEmpty }

    /// What to write, by name, then what to forget.
    var parameters: Parameters {
        var parameters: Parameters = [:]
        for (option, value) in values.sorted(by: { $0.key < $1.key }) { parameters[option] = value }
        parameters["delete"] = removals.listed
        return parameters
    }

    /// Written by Proxmox alone, or by a job made for it.
    private static let kept: Set = [
        "digest", "lock", "meta", "parent", "running-nets-host-mtu", "runningcpu", "runningmachine", "snapstate", "snaptime", "template", "unprivileged",
    ]

    /// Proxmox lists unused disks and the memory of a hibernated machine itself. Both can be thrown away.
    private static func isOnlyForgotten(_ option: String) -> Bool { option.family == "unused" || option == "vmstate" }
}

extension Set<String> {
    /// How Proxmox takes the names of several options. `nil` when there is none.
    var listed: String? { isEmpty ? nil : sorted().joined(separator: ",") }
}

extension Configuration {
    fileprivate func acceptable(after old: Configuration) -> Configuration {
        var result = self
        for (option, text) in options where old[option] != text && OptionLayout.of(option) != nil {
            let before = Fields(old[option] ?? "")
            var fields = Fields(text)
            // Refused by Proxmox: a name with nothing after it.
            for name in fields.names where fields[name] == "" { fields[name] = nil }
            if ["net", "ipconfig"].contains(option.family) {
                // A gateway only goes with a fixed address. Cloud-init gives up on both when it stands next to `dhcp`.
                for (address, gateway) in [("ip", "gw"), ("ip6", "gw6")] where fields[address]?.contains("/") != true { fields[gateway] = nil }
            } else if let disk = disk(option), disk.volume == old.disk(option)?.volume {
                // This would not change its size, only what Proxmox believes it to be.
                fields["size"] = before["size"]
            }
            result[option] = fields.matches(before) ? old[option] : fields.isEmpty ? nil : fields.text
        }
        // An order that names a device that is gone is refused.
        if old["boot"] != self["boot"], Fields(self["boot"] ?? "")["order"] != nil { result[.bootDevices].removeAll { self[$0] == nil } }
        // To forget an unused disk destroys it. One that is plugged in again leaves the list by itself.
        let plugged = Set(disks.map(\.volume))
        for slot in old.slots(of: "unused") where self[slot] == nil {
            if let volume = old.disk(slot)?.volume, plugged.contains(volume) { result[slot] = old[slot] }
        }
        return result
    }
}

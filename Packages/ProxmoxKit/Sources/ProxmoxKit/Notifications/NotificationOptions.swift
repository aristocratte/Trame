/// The options of a target, of a rule or of a metric server, as Proxmox writes them: some have several values, each sent on its own.
struct NotificationOptions {
    private var values: [String: [String]] = [:]

    /// An empty one is not set.
    mutating func set(_ name: String, _ value: String?) { set(name, value.map { $0.isEmpty ? [] : [$0] } ?? []) }
    mutating func set(_ name: String, _ list: [String]) { values[name] = list.isEmpty ? nil : list }

    /// A secret. Empty when it was not typed: it is never sent then, and what the server has stays.
    mutating func keep(_ name: String, _ secret: String) { values[name] = [secret] }

    /// All of them, for something new.
    var creation: Parameters { change(from: NotificationOptions()) }

    /// Those that differ, and the names of those that are gone.
    ///
    /// - Parameter listingRemovals: with commas, for the calls that take them in one text.
    func change(from old: NotificationOptions, listingRemovals: Bool = false) -> Parameters {
        var parameters: Parameters = [:]
        for (name, list) in values.sorted(by: { $0.key < $1.key }) where list != old.values[name] && list != [""] { parameters.add(list, as: name) }
        let removals = old.values.keys.filter { values[$0] == nil }.sorted()
        parameters.add(listingRemovals && !removals.isEmpty ? [removals.joined(separator: ",")] : removals, as: "delete")
        return parameters
    }
}

extension NotificationOrigin {
    init(_ entry: Payload) throws(ProxmoxError) { self = NotificationOrigin(rawValue: try entry["origin"].decodeIfPresent() ?? "") ?? .own }
}

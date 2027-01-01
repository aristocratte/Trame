/// One firewall: that of the whole server, of a host or of a machine. Of a group, only the rules mean anything.
public struct Firewall: Hashable, Sendable {
    /// `enable`, `policy_in`… read and changed with a `Setting`, like the options of a machine.
    public var options: Configuration
    /// In the order they are tried: the first that matches decides.
    public var rules: [FirewallRule]
    /// Names for addresses, usable in the rules.
    public var aliases: [FirewallAlias]
    /// Names for groups of addresses, usable in the rules as `+name`.
    public var addressSets: [AddressSet]
    /// Go back with a change: Proxmox then refuses it if somebody else has changed the same part in between.
    public let digests: Digests
    /// Proxmox filters nothing anywhere while the firewall of the datacenter is off, which is how it is installed. `nil` when this account may not see it.
    public var datacenterIsOn: Bool?

    /// One for each part, so that two people can change different parts at once.
    public struct Digests: Hashable, Sendable {
        private var byPart: [Part: String] = [:]

        public init() {}

        subscript(part: Part) -> String? {
            get { byPart[part] }
            set { byPart[part] = newValue }
        }
    }

    /// What is read, and changed, on its own.
    enum Part: Hashable, Sendable {
        case options, rules, aliases, addressSets
        case addresses(of: String)
        /// Only ever read.
        case log

        /// What follows `/nodes/pve/lxc/109/firewall`.
        var path: [String] {
            switch self {
            case .options: ["options"]
            case .rules: ["rules"]
            case .aliases: ["aliases"]
            case .addressSets: ["ipset"]
            case .addresses(let set): ["ipset", set]
            case .log: ["log"]
            }
        }
    }

    public init(
        options: Configuration = Configuration(), rules: [FirewallRule] = [], aliases: [FirewallAlias] = [], addressSets: [AddressSet] = [],
        digests: Digests = Digests(), datacenterIsOn: Bool? = nil
    ) {
        self.options = options
        self.rules = rules
        self.aliases = aliases
        self.addressSets = addressSets
        self.digests = digests
        self.datacenterIsOn = datacenterIsOn
    }
}

public struct FirewallAlias: Hashable, Sendable, Identifiable {
    public let name: String
    /// `192.168.1.0/24`
    public let address: String
    public let comment: String?

    public var id: String { name }

    public init(name: String, address: String, comment: String? = nil) {
        self.name = name
        self.address = address
        self.comment = comment
    }
}

public struct AddressSet: Hashable, Sendable, Identifiable {
    public let name: String
    public let comment: String?
    public let entries: [Entry]

    public struct Entry: Hashable, Sendable, Identifiable {
        public let address: String
        /// Taken out of the set rather than put in.
        public let isExcluded: Bool
        public let comment: String?

        public var id: String { address }

        public init(address: String, isExcluded: Bool = false, comment: String? = nil) {
            self.address = address
            self.isExcluded = isExcluded
            self.comment = comment
        }
    }

    public var id: String { name }

    public init(name: String, comment: String? = nil, entries: [Entry]) {
        self.name = name
        self.comment = comment
        self.entries = entries
    }
}

extension ProxmoxClient {
    public func firewall(of place: FirewallPlace) async throws(ProxmoxError) -> Firewall {
        var digests = Firewall.Digests()
        func read(_ part: Firewall.Part) async throws(ProxmoxError) -> Payload? {
            guard let path = place.path(of: part) else { return nil }
            let answer = try await api.call(.get, path)
            digests[part] = answer.digest
            return answer
        }

        let options = try await read(.options).map(Configuration.init(options:)) ?? Configuration()
        let rules = try await read(.rules)?.elements().map(FirewallRule.init(entry:)) ?? []
        let aliases = try await read(.aliases)?.elements().map(FirewallAlias.init(entry:)) ?? []
        var sets: [AddressSet] = []
        for set in try await read(.addressSets)?.elements() ?? [] {
            let name: String = try set["name"].decode()
            let entries = try await read(.addresses(of: name))?.elements().map(AddressSet.Entry.init(entry:)) ?? []
            sets.append(AddressSet(name: name, comment: try set["comment"].decodeIfPresent(), entries: entries))
        }
        let datacenterIsOn: Bool? = switch place {
        case .datacenter: options[.firewallIsOn]
        case .host, .machine: try await datacenterFirewallIsOn()
        case .group: nil
        }
        return Firewall(options: options, rules: rules, aliases: aliases, addressSets: sets, digests: digests, datacenterIsOn: datacenterIsOn)
    }

    private func datacenterFirewallIsOn() async throws(ProxmoxError) -> Bool? {
        do {
            return try Configuration(options: await api.call(.get, ["cluster", "firewall", "options"]))[.firewallIsOn]
        } catch {
            // An account can look after one machine without seeing the datacenter.
            guard case .forbidden = error else { throw error }
            return nil
        }
    }
}

extension Payload {
    /// The options carry their digest, and a list repeats its own in every entry. An empty list has none.
    var digest: String? {
        let holder = (try? elements())?.first ?? self
        return String(loose: holder["digest"].value)
    }
}

extension Configuration {
    fileprivate init(options: Payload) throws(ProxmoxError) {
        var texts: [String: String] = [:]
        for (option, value) in options.fields where option != "digest" { texts[option] = try value.decodeIfPresent() }
        // Put up for a minute, see `raiseFirewall`: Proxmox gives the time it was put up at.
        if let enable = texts["enable"].flatMap(Int.init), enable > 1 { texts["enable"] = "1" }
        self.init(texts)
    }
}

extension FirewallAlias {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        self.init(name: try entry["name"].decode(), address: try entry["cidr"].decode(), comment: try entry["comment"].decodeIfPresent())
    }
}

extension AddressSet.Entry {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        self.init(address: try entry["cidr"].decode(), isExcluded: try entry["nomatch"].decodeIfPresent() ?? false, comment: try entry["comment"].decodeIfPresent())
    }
}

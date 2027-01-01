/// What a firewall stands in front of, or the rules several of them share.
public enum FirewallPlace: Hashable, Sendable {
    /// Every host of the server. While it is off, Proxmox filters nothing anywhere, not even in front of a machine.
    case datacenter
    case host(Node.ID)
    case machine(Machine)
    /// A security group: rules with a name, inserted whole among the others.
    case group(String)
}

extension FirewallPlace {
    /// Where a part of it is read and changed. `nil` when there is no such part: a host uses the names of the datacenter, and a group is nothing but rules.
    func path(of part: Firewall.Part) -> [String]? {
        switch (self, part) {
        case (.datacenter, .log), (.host, .aliases), (.host, .addressSets), (.host, .addresses): nil
        case (.datacenter, _): ["cluster", "firewall"] + part.path
        case (.host(let node), _): ["nodes", node, "firewall"] + part.path
        case (.machine(let machine), _): machine.path + ["firewall"] + part.path
        case (.group(let name), .rules): ["cluster", "firewall", "groups", name]
        case (.group, _): nil
        }
    }
}

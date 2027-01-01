// What can be set on a firewall. Some options only exist for a machine, for a host or for the whole server.

extension Setting where Value == Bool {
    /// Of a machine, and of the whole server.
    public static var firewallIsOn: Setting { Setting("enable", fallback: false, spelled: .flag) }
    /// Of a host: it is filtered as soon as the whole server is, unless it is written that it is not.
    public static var hostIsFiltered: Setting { Setting("enable", fallback: true, spelled: .flag) }

    // Of a machine.

    /// The documentation says that it is off unless it is written, and the code of Proxmox only stops it for a written `0`.
    public static var allowsDHCP: Setting { Setting("dhcp", fallback: true, spelled: .flag) }
    public static var allowsRouterAdvertisement: Setting { Setting("radv", fallback: false, spelled: .flag) }
    /// Drops what does not come from the card's own hardware address.
    public static var filtersHardwareAddresses: Setting { Setting("macfilter", fallback: true, spelled: .flag) }
    /// Drops what does not come from the addresses given to the card.
    public static var filtersAddresses: Setting { Setting("ipfilter", fallback: false, spelled: .flag) }

    // Of a machine and of a host.

    public static var allowsNeighborDiscovery: Setting { Setting("ndp", fallback: true, spelled: .flag) }

    // Of a host.

    /// Holds back whoever opens connections by the hundred without ever using them.
    public static var resistsFloods: Setting { Setting("protection_synflood", fallback: false, spelled: .flag) }
    /// Drops what pretends to come from a broadcast address.
    public static var stopsSmurfs: Setting { Setting("nosmurfs", fallback: true, spelled: .flag) }
    /// Drops the combinations of flags no real program sends.
    public static var stopsImpossibleFlags: Setting { Setting("tcpflags", fallback: false, spelled: .flag) }
    public static var allowsInvalidPackets: Setting { Setting("nf_conntrack_allow_invalid", fallback: false, spelled: .flag) }
    public static var logsConnections: Setting { Setting("log_nf_conntrack", fallback: false, spelled: .flag) }
    /// The newer firewall of Proxmox, since 8.2.
    public static var usesNftables: Setting { Setting("nftables", fallback: false, spelled: .flag) }

    // Of the whole server.

    /// Also filters what is not IP, between the machines.
    public static var filtersFrames: Setting { Setting("ebtables", fallback: true, spelled: .flag) }
}

extension Setting where Value == String {
    /// `ACCEPT`, `DROP`, `REJECT`: what happens when no rule matches. Of a machine, and of the whole server.
    public static var incomingPolicy: Setting { Setting("policy_in", fallback: "DROP", spelled: .text) }
    public static var outgoingPolicy: Setting { Setting("policy_out", fallback: "ACCEPT", spelled: .text) }
    /// `ACCEPT` or `DROP`, of the whole server since 8.3. Only the firewall made with nftables looks at it.
    public static var forwardedPolicy: Setting { Setting("policy_forward", fallback: "ACCEPT", spelled: .text) }

    /// `nolog`, `info`, `warning`, `err`… Of a machine and of a host.
    public static var incomingLog: Setting { log("log_level_in") }
    public static var outgoingLog: Setting { log("log_level_out") }
    // Of a host.
    public static var forwardedLog: Setting { log("log_level_forward") }
    public static var smurfLog: Setting { log("smurf_log_level") }
    public static var impossibleFlagsLog: Setting { log("tcp_flags_log_level") }

    /// `ftp,sip`: protocols whose second connection is let through with the first. Of a host.
    public static var connectionHelpers: Setting { Setting("nf_conntrack_helpers", fallback: "", spelled: .text) }

    private static func log(_ option: String) -> Setting { Setting(option, fallback: "nolog", spelled: .text) }
}

extension Setting where Value == Int? {
    // Of a host. `nil`: what Proxmox usually does.

    /// New connections in a second from one address, and how many at once before that counts.
    public static var floodRate: Setting { Setting("protection_synflood_rate", fallback: nil, spelled: .maybe) }
    public static var floodBurst: Setting { Setting("protection_synflood_burst", fallback: nil, spelled: .maybe) }
    public static var mostConnections: Setting { Setting("nf_conntrack_max", fallback: nil, spelled: .maybe) }
    /// In seconds.
    public static var idleConnectionLife: Setting { Setting("nf_conntrack_tcp_timeout_established", fallback: nil, spelled: .maybe) }
    public static var halfOpenConnectionLife: Setting { Setting("nf_conntrack_tcp_timeout_syn_recv", fallback: nil, spelled: .maybe) }
}

/// How much the journal may take in, so that a flood of packets does not fill the disk: `enable=1,rate=1/second,burst=5`.
public struct LogLimit: Hashable, Sendable {
    public enum Unit: String, Hashable, Sendable, CaseIterable {
        case second, minute, hour, day
    }

    public var isOn = true
    public var lines = 1
    public var unit = Unit.second
    /// Lines let through before the limit counts.
    public var burst = 5

    public init() {}
}

extension Setting where Value == LogLimit {
    /// Of the whole server.
    public static var logLimit: Setting {
        Setting("log_ratelimit", fallback: LogLimit(), spelled: Spelling(read: LogLimit.init(text:), write: \.text))
    }
}

extension LogLimit {
    fileprivate init(text: String) {
        let fields = Fields(text)
        let rate = (fields["rate"] ?? "").split(separator: "/")
        // Proxmox also takes the switch without its name: `1,rate=1/second`.
        isOn = fields["enable"] != "0" && !text.hasPrefix("0")
        if let lines = rate.first.flatMap({ Int($0) }) { self.lines = lines }
        if let unit = rate.last.flatMap({ Unit(rawValue: String($0)) }) { self.unit = unit }
        if let burst = fields["burst"].flatMap(Int.init) { self.burst = burst }
    }

    fileprivate var text: String { "enable=\(isOn ? 1 : 0),rate=\(lines)/\(unit.rawValue),burst=\(burst)" }
}

import ProxmoxKit

/// A rule being written. Keeps all that has been typed, whatever is chosen in the end, and is a rule only once it makes sense.
nonisolated struct RuleDraft: Equatable {
    enum Matter: Hashable {
        /// `SSH`: Proxmox knows the protocol and the ports.
        case service(String)
        case ownPorts
        /// Rules of the whole cluster, inserted at this place.
        case group
    }

    enum Transport: Hashable, CaseIterable {
        case tcp, udp, icmp, all, other
    }

    /// `nil` for a new one.
    let place: FirewallRule.ID?
    private let isOn: Bool
    /// What this editor does not show, and must not lose.
    private let original: FirewallRule

    var direction = FirewallRule.Direction.incoming
    var verdict = Verdict.accept
    var matter = Matter.service("SSH")
    var transport = Transport.tcp
    /// `gre`, `47`: for the ones without a button.
    var otherTransport = ""
    var ports = ""
    var sourcePorts = ""
    /// `echo-request`. Empty: every message.
    var message = ""
    var group = ""
    /// `nil`: anywhere. Empty: somewhere that has still to be typed.
    var source: String?
    var destination: String?
    var card = ""
    var log = ""
    var comment = ""

    init(_ matter: Matter = .service("SSH")) {
        (place, isOn, original, self.matter) = (nil, true, FirewallRule(), matter)
    }

    init(_ rule: FirewallRule, isNew: Bool = false) {
        (place, isOn, original) = (isNew ? nil : rule.id, rule.isOn, rule)
        (source, destination) = (rule.source, rule.destination)
        (card, log, comment) = (rule.card ?? "", rule.log ?? "", rule.comment ?? "")
        sourcePorts = rule.sourcePort ?? ""
        guard let verdict = rule.verdict else {
            (matter, group) = (.group, rule.action)
            return
        }
        (direction, self.verdict) = (rule.direction, verdict)
        if let macro = rule.macro {
            matter = .service(macro)
            return
        }
        matter = .ownPorts
        switch rule.transport {
        case nil: transport = .all
        case "tcp": transport = .tcp
        case "udp": transport = .udp
        case "icmp": transport = .icmp
        case let other?: (transport, otherTransport) = (.other, other)
        }
        // Older rules have the kind of message where others have their ports.
        if hasMessages { message = rule.icmpType ?? rule.destinationPort ?? "" } else { ports = rule.destinationPort ?? "" }
    }

    /// `tcp`, or `nil` for all of them.
    private var transportName: String? {
        switch transport {
        case .tcp: "tcp"
        case .udp: "udp"
        case .icmp: "icmp"
        case .all: nil
        case .other: otherTransport.trimmingCharacters(in: .whitespaces).lowercased()
        }
    }

    var hasPorts: Bool { matter == .ownPorts && PortText.areUsed(by: transportName) }

    /// ICMP has kinds of messages instead.
    var hasMessages: Bool { matter == .ownPorts && ["icmp", "icmpv6", "ipv6-icmp"].contains(transportName) }

    /// The rule as typed so far, to say it in words.
    var sketch: FirewallRule {
        func filled(_ text: String) -> String? { text.isEmpty ? nil : text }
        var rule = original
        (rule.id, rule.isOn) = (place ?? 0, isOn)
        (rule.macro, rule.transport, rule.icmpType, rule.sourcePort, rule.destinationPort) = (nil, nil, nil, nil, nil)
        (rule.source, rule.destination) = (nil, nil)
        (rule.card, rule.log, rule.comment) = (filled(card), filled(log), filled(comment))
        if matter == .group {
            (rule.direction, rule.action, rule.log) = (.group, group, nil)
            return rule
        }
        (rule.direction, rule.action) = (direction, verdict.rawValue)
        (rule.source, rule.destination) = (source.map { $0.isEmpty ? "…" : $0 }, destination.map { $0.isEmpty ? "…" : $0 })
        if case .service(let name) = matter {
            rule.macro = name
        } else {
            rule.transport = transportName.flatMap(filled)
            if hasMessages { rule.icmpType = filled(message) }
            if hasPorts { (rule.sourcePort, rule.destinationPort) = (filled(sourcePorts), filled(ports)) }
        }
        return rule
    }

    /// `nil` as long as Proxmox would turn something down.
    var rule: FirewallRule? {
        var rule = sketch
        do throws(Fault) {
            if matter == .group { rule.action = try GroupText.checked(group, unlike: []) }
            if matter == .ownPorts, transport == .other { rule.transport = try checkedTransport() }
            if hasPorts {
                rule.sourcePort = try checked(sourcePorts, by: PortText.checked)
                rule.destinationPort = try checked(ports, by: PortText.checked)
            }
            if matter != .group {
                if let source { rule.source = try AddressText.inRule(source) }
                if let destination { rule.destination = try AddressText.inRule(destination) }
            }
        } catch { return nil }
        return rule
    }

    private func checked(_ text: String, by check: (String) throws(Fault) -> String) throws(Fault) -> String? {
        let text = try check(text)
        return text.isEmpty ? nil : text
    }

    /// The other way round, what came from somewhere goes there.
    mutating func turn(_ direction: FirewallRule.Direction) {
        guard direction != self.direction else { return }
        if (self.direction == .outgoing) != (direction == .outgoing) { swap(&source, &destination) }
        self.direction = direction
        // Proxmox only drops what it hands on: nobody would hear of a refusal.
        if direction == .forwarded, verdict == .refuse { verdict = .ignore }
    }


    func checkedTransport() throws(Fault) -> String {
        let name = transportName ?? ""
        let isNumber = Int(name).map { (0...255).contains($0) }
        guard isNumber ?? (name.wholeMatch(of: /[a-z][a-z0-9.\-]+/) != nil) else { throw Fault("Un nom comme gre, ou un numéro de 0 à 255") }
        return name
    }
}

/// The messages of ICMP, as Proxmox names them. People know a few of them.
nonisolated enum MessageKind {
    static func choices(inVersion6: Bool) -> [Choice<String>] {
        [
            Choice("", "Tous les messages"), Choice("echo-request", "Ping (echo-request)"), Choice("echo-reply", "Réponse au ping (echo-reply)"),
            Choice("destination-unreachable", "Injoignable (destination-unreachable)"), Choice("time-exceeded", "Délai dépassé (time-exceeded)"),
        ] + (inVersion6 ? version6 : version4).split(separator: " ").map { Choice(String($0), String($0)) }
    }

    private static let version4 = """
        network-unreachable host-unreachable protocol-unreachable port-unreachable fragmentation-needed source-route-failed network-unknown host-unknown \
        network-prohibited host-prohibited TOS-network-unreachable TOS-host-unreachable communication-prohibited host-precedence-violation precedence-cutoff \
        source-quench redirect network-redirect host-redirect TOS-network-redirect TOS-host-redirect router-advertisement router-solicitation \
        ttl-zero-during-transit ttl-zero-during-reassembly parameter-problem ip-header-bad required-option-missing timestamp-request timestamp-reply \
        address-mask-request address-mask-reply
        """

    private static let version6 = """
        no-route communication-prohibited beyond-scope address-unreachable port-unreachable failed-policy reject-route packet-too-big \
        ttl-zero-during-transit ttl-zero-during-reassembly parameter-problem bad-header unknown-header-type unknown-option router-solicitation \
        router-advertisement neighbor-solicitation neighbor-advertisement redirect
        """
}

/// How much of what happens goes to the journal. Proxmox writes the same thing at every level: the name is for those who sort it later.
nonisolated enum LogLevel {
    static let choices: [Choice<String>] = [
        Choice("info", "Information (info)"), Choice("notice", "Remarque (notice)"), Choice("warning", "Avertissement (warning)"), Choice("err", "Erreur (err)"),
        Choice("crit", "Critique (crit)"), Choice("alert", "Alerte (alert)"), Choice("emerg", "Urgence (emerg)"), Choice("debug", "Débogage (debug)"),
    ]
}

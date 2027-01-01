import ProxmoxKit

/// A ready-made service, as Proxmox calls it and as people do.
nonisolated struct Service: Hashable, Identifiable, Sendable {
    /// `SSH`: what goes in the rule, as its macro.
    let name: String
    /// « Connexion à distance »
    let words: String
    /// `TCP 22`. Empty when only the server knows.
    let ports: String
    let kind: Kind

    var id: String { name }

    enum Kind: Sendable {
        case remote, web, mail, files, database, network, tunnel, screen, printing, clock, watching, people, other

        var symbol: String {
            switch self {
            case .remote: "terminal"
            case .web: "globe"
            case .mail: "envelope"
            case .files: "folder"
            case .database: "cylinder.split.1x2"
            case .network: "point.3.connected.trianglepath.dotted"
            case .tunnel: "lock.shield"
            case .screen: "display"
            case .printing: "printer"
            case .clock: "clock"
            case .watching: "waveform.path.ecg"
            case .people: "person.2"
            case .other: "square.grid.2x2"
            }
        }
    }

    init(_ name: String, _ words: String, _ ports: String, _ kind: Kind) {
        (self.name, self.words, self.ports, self.kind) = (name, words, ports, kind)
    }

    var symbol: String {
        switch name {
        case "HTTPS": "lock"
        case "Ping": "dot.radiowaves.left.and.right"
        default: kind.symbol
        }
    }

    /// In a sentence: « Accepter le ping ».
    var spoken: String {
        switch name {
        case "Ping": "le ping"
        case "Web": "HTTP et HTTPS"
        case "Mail": "le courrier"
        default: name
        }
    }

    static func named(_ name: String) -> Service { known[name] ?? Service(name, "", "", .other) }

    /// What most machines need, first.
    static let usual = ["SSH", "HTTP", "HTTPS", "Ping", "DNS"].map(named)

    /// All the server has, with our words when we have some and its own otherwise.
    static func offered(by macros: [FirewallMacro]) -> [Service] {
        macros.map { known[$0.name] ?? Service($0.name, $0.summary, "", .other) }
    }
}

nonisolated extension Service {
    /// Whether it uses this port, read in `ports`: `TCP 3300, 6789, 6800 à 7300`, `TCP, UDP 53`, `UDP 500, ESP`.
    func covers(_ transport: String, port: Int?) -> Guess {
        if ports.isEmpty { return .unsure }
        var (speaking, hasPorts) = ([String](), false)
        for part in ports.components(separatedBy: ", ") {
            var words = part.split(separator: " ").map(String.init)
            if let name = words.first, name.first?.isLetter == true {
                // `TCP, UDP 53`: both speak of what follows. `UDP 500, ESP`: the first is over.
                if hasPorts { (speaking, hasPorts) = ([], false) }
                speaking.append(name.lowercased())
                words.removeFirst()
            }
            let numbers = words.compactMap(Int.init)
            guard let first = numbers.first, let last = numbers.last else {
                if speaking.contains(transport), !PortText.areUsed(by: transport) { return .yes }
                continue
            }
            hasPorts = true
            if let port, speaking.contains(transport), first <= port, port <= last { return .yes }
        }
        return .no
    }

    /// Whose only port this is: 22 is SSH. Beside HTTP and HTTPS, a port of the web is anybody’s: 8080 has no name.
    static func named(after transport: String, port: Int?) -> Service? {
        port.flatMap { port in all.first { $0.ports == "\(transport.uppercased()) \(port)" && ($0.kind != .web || usual.contains($0)) } }
    }
}

nonisolated extension [Service] {
    /// By name, by what it is for or by port, those whose name starts with what is typed first.
    func matching(_ query: String) -> [Service] {
        let query = query.trimmingCharacters(in: .whitespaces)
        func ranks(_ service: Service) -> Int? {
            if service.name.range(of: query, options: [.caseInsensitive, .anchored]) != nil { return 0 }
            if service.ports.split(whereSeparator: { !$0.isNumber }).contains(where: { $0 == query }) { return 1 }
            if "\(service.name) \(service.words)".range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil { return 2 }
            return nil
        }
        return compactMap { service in ranks(service).map { (service, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

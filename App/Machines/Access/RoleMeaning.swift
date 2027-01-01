import ProxmoxKit

/// What a role allows somewhere, in the words of the person who will do it.
nonisolated struct RoleMeaning: Equatable {
    /// « Utiliser »
    let title: String
    /// « Voir son état, ouvrir la console, démarrer et arrêter »
    let detail: String
    /// Of all that can be allowed there, 0 to 1.
    let share: Double

    private typealias Level = PrivilegeWords.Level

    /// - Parameters:
    ///   - all: every role there is, to know what a role could allow and does not.
    ///   - place: on a machine, unless it is said otherwise.
    init(_ role: AccessRole, among all: [AccessRole], at place: AccessPlace = .machine(0)) {
        let allowed = role.privileges(at: place)
        let possible = all.reduce(into: Set<String>()) { $0.formUnion($1.privileges(at: place)) }.union(allowed)
        let levels = Dictionary(grouping: allowed) { AccessArea(of: $0) }.mapValues { Self.level(of: Set($0)) }
        let areas = AccessArea.allCases.filter { levels[$0] != nil }
        // Where there are several things to be about, the one it is about is said.
        let subject = place.areas.count > 1 ? areas.first.map { " \($0.words)" } ?? "" : ""
        let words = Self.words(for: allowed)

        share = possible.isEmpty ? 0 : Double(allowed.count) / Double(possible.count)
        title = if allowed == possible, allowed.contains(PrivilegeWords.sharing) {
            "Tout contrôler"
        } else if areas.count > 1 {
            Self.verb(for: areas.compactMap { levels[$0] }.max() ?? .nothing)
        } else {
            switch Self.level(of: allowed) {
            case .nothing: "Aucun accès"
            // One right on its own says what it is.
            case .special: words.first?.sentence ?? role.name
            case let level: Self.verb(for: level) + subject
            }
        }
        detail = if allowed.isEmpty {
            "Annule tout autre accès à \(place.areas == [.machines] && !place.hasContents ? "cette machine" : "cet endroit")"
        } else if allowed == possible {
            "Tout, y compris donner des accès"
        } else if allowed == possible.subtracting([PrivilegeWords.sharing]) {
            "Tout, sauf donner des accès"
        } else if areas.count > 1 {
            Self.overview(of: levels, in: areas, isSharing: allowed.contains(PrivilegeWords.sharing))
        } else {
            words.joined(separator: ", ").sentence
        }
    }

    private static func verb(for level: Level) -> String {
        switch level {
        case .nothing: "Aucun accès"
        case .see: "Voir"
        case .copy: "Cloner"
        case .special, .use: "Utiliser"
        case .configure: "Configurer"
        case .administer, .everything: "Administrer"
        }
    }

    private static func level(of allowed: Set<String>) -> Level { allowed.map { PrivilegeWords.of($0).level }.max() ?? .nothing }

    /// « Administrer les machines et les stockages, voir le serveur »
    private static func overview(of levels: [AccessArea?: Level], in areas: [AccessArea], isSharing: Bool) -> String {
        if !isSharing, areas.count > 3, areas.allSatisfy({ levels[$0] == .see }) { return "Tout, sans rien changer" }
        func level(of areas: [AccessArea]) -> Level { areas.compactMap { levels[$0] }.max() ?? .nothing }
        let phrases = Dictionary(grouping: areas) { verb(for: level(of: [$0])) }.sorted { level(of: $0.value) > level(of: $1.value) }.map { verb, areas in
            "\(verb.lowercased()) \(areas.map(\.words).formatted(.list(type: .and).locale(.french)))"
        }
        return (phrases + (isSharing ? [PrivilegeWords.of(PrivilegeWords.sharing).words] : [])).joined(separator: ", ").sentence
    }

    private static func words(for allowed: Set<String>) -> [String] {
        var known = PrivilegeWords.all.filter { allowed.contains($0.name) }
        if allowed.isSuperset(of: PrivilegeWords.settings) {
            known.removeAll { PrivilegeWords.settings.contains($0.name) }
            known.append(PrivilegeWords("", "changer tous ses réglages"))
        }
        // Whoever can do several things can see what he does them to.
        if known.count > 2 { known.removeAll { $0.level == .see } }
        return known.map(\.words) + allowed.subtracting(PrivilegeWords.all.map(\.name)).sorted()
    }
}

nonisolated extension AccessRole {
    /// Those that mean something there. A role on storages gives nothing on a machine.
    func privileges(at place: AccessPlace) -> Set<String> {
        Set(privileges.filter { privilege in privilege == PrivilegeWords.sharing || AccessArea(of: privilege).map(place.areas.contains) ?? (place == .server) })
    }
}

nonisolated extension [AccessRole] {
    var forMachines: (main: [AccessRole], others: [AccessRole]) { useful(at: .machine(0)) }

    /// What can usefully be given there, from the least to the most. The one that takes everything away comes last.
    ///
    /// Several roles can allow the same there and differ elsewhere: `others` has all but the one that allows the least elsewhere. Where a role can be
    /// about several things, those that are about a single one, other than machines, are there too: they are seldom what is meant.
    func useful(at place: AccessPlace) -> (main: [AccessRole], others: [AccessRole]) {
        let useful = filter { !$0.privileges(at: place).isEmpty || $0.privileges.isEmpty }.sorted { left, right in
            func order(_ role: AccessRole) -> (Int, Int, String) {
                (role.privileges.isEmpty ? .max : role.privileges(at: place).count, role.privileges.count, role.name)
            }
            return order(left) < order(right)
        }
        var seen: Set<Set<String>> = []
        let main = useful.filter { role in
            let areas = Set(role.privileges(at: place).compactMap(AccessArea.init(of:)))
            return (place.areas.count == 1 || areas.count != 1 || areas.contains(.machines)) && seen.insert(role.privileges(at: place)).inserted
        }
        return (main, useful.filter { !main.contains($0) })
    }
}

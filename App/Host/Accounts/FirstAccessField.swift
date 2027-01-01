import ProxmoxKit
import SwiftUI

/// What somebody new may do at once. The rest is given later, place by place.
nonisolated struct FirstAccess: Hashable {
    enum Level: CaseIterable { case none, see, use, everything }

    /// `nil` until it is chosen: nobody should be given something without a thought.
    var level: Level?
    /// `nil`: wherever it means something.
    var machines: Set<Machine.ID>?

    var isChosen: Bool { level != nil && !(hasPlaces && machines?.isEmpty == true) }

    /// Whether it can be kept to some machines.
    var hasPlaces: Bool { level == .see || level == .use }

    func grants(to holder: AccessHolder) -> [AccessGrant] {
        let (role, everywhere): (String, AccessPlace) = switch level {
        case nil, .none?: ("", .server)
        case .see: ("PVEAuditor", .server)
        case .use: ("PVEVMUser", .machines)
        case .everything: ("Administrator", .server)
        }
        if role.isEmpty { return [] }
        let places = hasPlaces ? machines?.sorted().map(AccessPlace.machine) ?? [everywhere] : [everywhere]
        return places.map { AccessGrant(path: $0.path, holder: holder, role: role, reachesBelow: true) }
    }
}

struct FirstAccessField: View {
    @Binding var access: FirstAccess
    let machines: [Machine]

    var body: some View {
        Field(title: "Ce qu’il pourra faire") {
            VStack(alignment: .leading, spacing: 12) {
                ChoiceGrid(minimum: 120) {
                    ForEach(FirstAccess.Level.allCases, id: \.self) { level in
                        ChoiceCard(title: level.title, isSelected: access.level == level) { access.level = level } picture: {
                            Image(systemName: level.symbol).font(.system(size: 26)).foregroundStyle(access.level == level ? Theme.accent : Theme.secondary)
                        }
                    }
                }
                if access.hasPlaces {
                    Segments(choices: [Choice(true, access.level == .see ? "Tout le serveur" : "Toutes les machines"), Choice(false, "Certaines machines")], selection: Binding {
                        access.machines == nil
                    } set: { access.machines = $0 ? nil : [] })
                }
                if access.hasPlaces, let chosen = access.machines {
                    ToggleSet(choices: machines.map { Choice(String($0.id), $0.name) }, selection: Binding { chosen.map(String.init) } set: { access.machines = Set($0.compactMap(Int.init)) })
                }
            }
        }
    }
}

nonisolated extension FirstAccess.Level {
    fileprivate var title: String {
        switch self {
        case .none: "Rien"
        case .see: "Regarder"
        case .use: "Utiliser"
        case .everything: "Tout"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .none: "hourglass"
        case .see: "eye"
        case .use: "power"
        case .everything: "slider.horizontal.3"
        }
    }
}

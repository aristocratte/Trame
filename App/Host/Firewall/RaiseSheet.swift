import ProxmoxKit
import SwiftUI

/// Asked before the firewall of the whole server goes up: who will still get in, and which machines begin to be filtered.
struct RaiseSheet: View {
    let desk: ServerFirewallDesk
    let host: String
    @State private var filtersHosts: Bool
    /// `nil` as long as the one that was chosen beforehand is good.
    @State private var chosen: Opening?

    init(desk: ServerFirewallDesk, host: String) {
        (self.desk, self.host) = (desk, host)
        _filtersHosts = State(initialValue: desk.own.firewall.options[.hostIsFiltered])
    }

    var body: some View {
        let wall = planned
        let opening = chosen ?? .advised(at: desk.doorstep, through: wall)
        let raised = wall.raised(letting: opening)
        SheetFrame(title: "Allumer le pare-feu", symbol: "shield", confirmation: "Allumer", isReady: desk.openness(of: raised) >= (desk.canRehearse ? .unsure : .yes)) {
            desk.raise(letting: opening, filteringHosts: filtersHosts)
        } content: {
            Segments(choices: [Choice(true, "Le serveur et ses machines"), Choice(false, "Ses machines seulement")], selection: $filtersHosts)
            if filtersHosts {
                Field(title: "Qui pourra encore entrer dans \(host)") {
                    VStack(spacing: 8) {
                        ForEach(Opening.offered(at: desk.doorstep, through: wall)) { offered in
                            ChoiceLine(title: offered.title(beside: wall), detail: offered.detail(beside: wall), isSelected: offered == opening) { chosen = offered }
                        }
                    }
                }
                .transition(.opacity)
            }
            Field(title: ["Depuis ce Mac", desk.doorstep.visitor?.text].compactMap(\.self).joined(separator: "   ")) {
                VStack(spacing: 2) {
                    ForEach(Door.allCases) { door in
                        let answer = raised.lets(desk.doorstep.arrival(at: door))
                        AnswerRow(title: door.title, symbol: door.symbol) {
                            Text(verbatim: "Port \(door.rawValue)").font(.small).monospacedDigit().foregroundStyle(Theme.secondary)
                            StateText(text: answer.words(isTried: desk.canRehearse), color: answer.color)
                        }
                    }
                }
            }
            let filtered = desk.guests.filter(\.isFiltered)
            if !filtered.isEmpty {
                Field(title: filtered.count == 1 ? "Machine qui sera filtrée" : "Machines qui seront filtrées") {
                    VStack(spacing: 2) {
                        ForEach(filtered) { guest in
                            let passage = Passage(.incoming, of: guest.firewall)
                            AnswerRow(title: guest.machine.name, symbol: guest.machine.symbol) {
                                StateText(text: guest.firewall.isClosed ? "Plus rien n’entrera" : passage.summary(naming: 4), color: guest.firewall.isClosed ? Theme.warning : Theme.good)
                            }
                        }
                    }
                }
            }
        }
        .animation(Motion.layout, value: filtersHosts)
    }

    private var planned: HostWall {
        var wall = desk.wall()
        wall.own.options[.hostIsFiltered] = filtersHosts
        return wall
    }
}

extension Opening {
    fileprivate func title(beside wall: HostWall) -> String {
        switch self {
        case .asWritten: wall.rules.isEmpty ? "Le réseau local" : "Le réseau local et ceux des règles"
        case .tailscale: "Le réseau local et mes appareils Tailscale"
        case .thisMac: "Le réseau local et ce Mac"
        case .everybody: "Tout le monde"
        }
    }

    fileprivate func detail(beside wall: HostWall) -> String? {
        switch self {
        case .asWritten: wall.trustedNetwork?.text
        case .tailscale(let range): range.text
        case .thisMac(let address): address.text
        case .everybody: nil
        }
    }
}

extension Door {
    fileprivate var title: String {
        switch self {
        case .pages: "Proxmox et Trame"
        case .shell: "SSH"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .pages: "macwindow"
        case .shell: "terminal"
        }
    }
}

extension Guess {
    /// Of a door. What cannot be told from here is tried for a minute, when there is one.
    fileprivate func words(isTried: Bool) -> String {
        switch self {
        case .yes: "Ouvert"
        case .unsure: isTried ? "Vérifié à l’allumage" : "Pas sûr"
        case .no: "Fermé"
        }
    }

    fileprivate var color: Color {
        switch self {
        case .yes: Theme.good
        case .unsure: Theme.warning
        case .no: Theme.danger
        }
    }
}

import ProxmoxKit
import SwiftUI

/// What can be set on the firewall of a host and on that of the whole server, as people find it.
nonisolated enum ServerFirewallOption {
    static let host = OptionEntry(.hostIsFiltered, "Filtrer aussi le serveur", "server.rack")
    static let floods = OptionEntry(.resistsFloods, "Freiner les inondations", "drop.halffull")

    static let flags = OptionEntry(.stopsImpossibleFlags, "Jeter les paquets impossibles", "flag.slash")
    static let smurfs = OptionEntry(.stopsSmurfs, "Jeter les fausses diffusions", "megaphone")
    static let invalid = OptionEntry(.allowsInvalidPackets, "Accepter les paquets égarés", "questionmark.diamond")
    static let neighbors = OptionEntry(.allowsNeighborDiscovery, "Découverte des voisins IPv6", "dot.radiowaves.left.and.right")
    static let frames = OptionEntry(.filtersFrames, "Filtrer ce qui n’est pas de l’IP", "rectangle.split.3x1")
    static let connections = OptionEntry(.logsConnections, "Noter les connexions suivies", "point.topleft.down.to.point.bottomright.curvepath")
    static let flagsLog = OptionEntry(.impossibleFlagsLog, "Journal des paquets impossibles", "text.page")
    static let smurfsLog = OptionEntry(.smurfLog, "Journal des fausses diffusions", "text.page")
    static let nftables = OptionEntry(.usesNftables, "Nouveau moteur (nftables)", "sparkles")
    static let forwarded = OptionEntry(.forwardedPolicy, "Le reste de ce qui traverse", "arrow.left.arrow.right")
    static let forwardedLog = OptionEntry(.forwardedLog, "Journal traversant", "text.page")
}

struct ServerFirewallOptionsBlock: View {
    let desk: ServerFirewallDesk
    /// `8.4.21`
    let version: String?
    @State private var setsLimits = false

    var body: some View {
        let (whole, own) = (desk.whole, desk.own)
        Block(title: "Réglages") {
            OptionGrid {
                SwitchRow(ServerFirewallOption.host, isOn: own.binding(.hostIsFiltered)).help("Éteint, seules les machines sont filtrées.")
                LogRow(entry: FirewallOption.incomingLog, level: own.binding(.incomingLog)).help("Note ce qu’aucune règle ne mentionne, à l’entrée.")
                SwitchRow(ServerFirewallOption.floods, isOn: own.binding(.resistsFloods)).help("SYN flood\u{00A0}: retient qui ouvre des connexions par centaines sans s’en servir.")
                LogRow(entry: FirewallOption.outgoingLog, level: own.binding(.outgoingLog)).help("Note ce qu’aucune règle ne mentionne, à la sortie.")
            }
            AdvancedFold {
                OptionGrid {
                    SwitchRow(ServerFirewallOption.flags, isOn: own.binding(.stopsImpossibleFlags)).help("tcpflags\u{00A0}: des combinaisons de drapeaux TCP qu’aucun programme n’envoie.")
                    LogRow(entry: ServerFirewallOption.flagsLog, level: own.binding(.impossibleFlagsLog))
                    SwitchRow(ServerFirewallOption.smurfs, isOn: own.binding(.stopsSmurfs)).help("nosmurfs\u{00A0}: ce qui prétend venir d’une adresse de diffusion.")
                    LogRow(entry: ServerFirewallOption.smurfsLog, level: own.binding(.smurfLog))
                    SwitchRow(ServerFirewallOption.neighbors, isOn: own.binding(.allowsNeighborDiscovery)).help("NDP\u{00A0}: sans elle, IPv6 ne trouve plus les autres machines.")
                    SwitchRow(ServerFirewallOption.frames, isOn: whole.binding(.filtersFrames)).help("ebtables\u{00A0}: entre les machines, sur tous les serveurs.")
                    SwitchRow(ServerFirewallOption.invalid, isOn: own.binding(.allowsInvalidPackets)).help("nf_conntrack_allow_invalid\u{00A0}: utile quand l’aller et le retour ne passent pas par le même chemin.")
                    SwitchRow(ServerFirewallOption.connections, isOn: own.binding(.logsConnections)).help("log_nf_conntrack")
                    if version.isAtLeast("8.2") {
                        SwitchRow(ServerFirewallOption.nftables, isOn: own.binding(.usesNftables)).help("Encore à l’essai chez Proxmox. Il filtre aussi ce que le serveur fait passer d’un réseau à l’autre.")
                    }
                    if own.firewall.options[.usesNftables], version.isAtLeast("8.3") {
                        PickerRow(ServerFirewallOption.forwarded, selection: whole.binding(.forwardedPolicy), choices: [Verdict.accept, .ignore].map { Choice($0.rawValue, $0.outcome) })
                        LogRow(entry: ServerFirewallOption.forwardedLog, level: own.binding(.forwardedLog))
                    }
                }
                Button("Limites et protocoles…") { setsLimits = true }.buttonStyle(.secondary)
            }
        }
        .sheet(isPresented: $setsLimits) { FirewallLimitsSheet(whole: whole, own: own) }
    }
}

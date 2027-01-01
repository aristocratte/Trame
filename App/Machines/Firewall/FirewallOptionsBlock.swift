import ProxmoxKit
import SwiftUI

/// What can be set on the firewall as a whole, as people find it.
nonisolated enum FirewallOption {
    static let isOn = OptionEntry(.firewallIsOn, "Pare-feu", "shield", keywords: "enable firewall protection filtrer")
    static let incomingPolicy = OptionEntry(.incomingPolicy, "Le reste de ce qui entre", "arrow.down.left", keywords: "policy_in input policy politique entrante drop reject accept")
    static let outgoingPolicy = OptionEntry(.outgoingPolicy, "Le reste de ce qui sort", "arrow.up.right", keywords: "policy_out output policy politique sortante drop reject accept")

    static let dhcp = OptionEntry(.allowsDHCP, "Recevoir une adresse par DHCP", "network", keywords: "dhcp ip automatique pare-feu")
    static let incomingLog = OptionEntry(.incomingLog, "Journal entrant", "text.page", keywords: "log_level_in log noter pare-feu")
    static let outgoingLog = OptionEntry(.outgoingLog, "Journal sortant", "text.page", keywords: "log_level_out log noter pare-feu")

    static let hardwareAddresses = OptionEntry(.filtersHardwareAddresses, "Vérifier l’adresse MAC", "barcode", keywords: "macfilter mac filter usurpation spoofing pare-feu")
    static let addresses = OptionEntry(.filtersAddresses, "Vérifier l’adresse IP", "checkmark.rectangle", keywords: "ipfilter ip filter usurpation spoofing pare-feu")
    static let neighborDiscovery = OptionEntry(.allowsNeighborDiscovery, "Découverte des voisins IPv6", "dot.radiowaves.left.and.right", keywords: "ndp neighbor discovery protocol pare-feu")
    static let routerAdvertisement = OptionEntry(.allowsRouterAdvertisement, "S’annoncer comme routeur IPv6", "wifi.router", keywords: "radv router advertisement pare-feu")

    static let rare = [addresses, neighborDiscovery, routerAdvertisement]
    static let all = [isOn, incomingPolicy, outgoingPolicy, dhcp, hardwareAddresses, incomingLog, outgoingLog] + rare
}

struct FirewallOptionsBlock: View {
    let desk: FirewallDesk

    var body: some View {
        Block(title: "Réglages") {
            OptionGrid {
                SwitchRow(FirewallOption.dhcp, isOn: desk.binding(.allowsDHCP))
                    .help("Laisse passer les réponses du serveur DHCP, même si le reste est ignoré.")
                LogRow(entry: FirewallOption.incomingLog, level: desk.binding(.incomingLog))
                    .help("Note ce qu’aucune règle ne mentionne, à l’entrée.")
                SwitchRow(FirewallOption.hardwareAddresses, isOn: desk.binding(.filtersHardwareAddresses))
                    .help("Arrête ce qui part avec une autre adresse MAC que celle de la carte.")
                LogRow(entry: FirewallOption.outgoingLog, level: desk.binding(.outgoingLog))
                    .help("Note ce qu’aucune règle ne mentionne, à la sortie.")
            }
            AdvancedFold(entries: FirewallOption.rare) {
                OptionGrid {
                    SwitchRow(FirewallOption.addresses, isOn: desk.binding(.filtersAddresses))
                        .help("Arrête ce qui part avec une autre adresse IP que celles données à la carte.")
                    SwitchRow(FirewallOption.neighborDiscovery, isOn: desk.binding(.allowsNeighborDiscovery))
                        .help("NDP\u{00A0}: sans elle, IPv6 ne trouve plus les autres machines.")
                    SwitchRow(FirewallOption.routerAdvertisement, isOn: desk.binding(.allowsRouterAdvertisement))
                        .help("RA\u{00A0}: à réserver à une machine qui sert de routeur.")
                }
            }
        }
    }
}

struct LogRow: View {
    let entry: OptionEntry
    @Binding var level: String

    var body: some View {
        PickerRow(entry, selection: $level, choices: [Choice("nolog", "Non")] + LogLevel.choices)
    }
}

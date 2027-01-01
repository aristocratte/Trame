import ProxmoxKit
import SwiftUI

/// Numbers that only make sense once they are typed whole: nothing is sent before the sheet is confirmed.
struct FirewallLimitsSheet: View {
    let whole: FirewallDesk
    let own: FirewallDesk
    @State private var host: Configuration
    @State private var limit: LogLimit

    /// Protocols that open a second connection by themselves, as Proxmox names them.
    private static let helpers = ["amanda", "ftp", "irc", "netbios-ns", "pptp", "sane", "sip", "snmp", "tftp"]

    init(whole: FirewallDesk, own: FirewallDesk) {
        (self.whole, self.own) = (whole, own)
        (_host, _limit) = (State(initialValue: own.firewall.options), State(initialValue: whole.firewall.options[.logLimit]))
    }

    var body: some View {
        let hostChange = ConfigurationChange(from: own.firewall.options, to: host)
        let isLimitChanged = limit != whole.firewall.options[.logLimit]
        SheetFrame(title: "Limites et protocoles", symbol: "gauge.with.dots.needle.67percent", confirmation: "Enregistrer", isReady: !hostChange.isEmpty || isLimitChanged, width: 620) {
            if !hostChange.isEmpty { own.ask(.options(hostChange)) }
            if isLimitChanged { whole.ask(whole.setting(.logLimit, to: limit)) }
        } content: {
            Field(title: "Connexions suivies") {
                VStack(spacing: 2) {
                    number("Au plus", "point.3.connected.trianglepath.dotted", .mostConnections, usually: 262_144, range: 32768...4_194_304)
                    number("Oubliées après un silence de", "hourglass", .idleConnectionLife, usually: 432_000, range: 7875...2_678_400, unit: "secondes")
                    number("Oubliées à moitié ouvertes après", "hourglass.bottomhalf.filled", .halfOpenConnectionLife, usually: 60, range: 30...60, unit: "secondes")
                }
            }
            if host[.resistsFloods] {
                Field(title: "Nouvelles connexions d’une même adresse") {
                    VStack(spacing: 2) {
                        number("Par seconde", "speedometer", .floodRate, usually: 200, range: 1...100_000)
                        number("D’un coup", "bolt", .floodBurst, usually: 1000, range: 1...100_000)
                    }
                }
            }
            Field(title: "Protocoles à deux connexions") {
                ToggleSet(choices: Self.helpers.map { Choice($0, $0) }, selection: Binding {
                    host[.connectionHelpers].split(separator: ",").map(String.init)
                } set: { host[.connectionHelpers] = $0.sorted().joined(separator: ",") })
                .help("nf_conntrack_helpers\u{00A0}: laisse passer la seconde connexion avec la première.")
            }
            Field(title: "Journal") {
                AnswerRow(title: "Le limiter", symbol: "text.page") { Switch(title: "Limiter le journal", isOn: $limit.isOn) }
                if limit.isOn {
                    AnswerRow(title: "Lignes", symbol: "list.bullet") {
                        NumberEntry(title: "Lignes", value: $limit.lines, range: 1...100_000).frame(width: 90)
                        PickerField(title: "Par", selection: $limit.unit, choices: LogLimit.Unit.allCases.map { Choice($0, $0.title) }).frame(width: 130)
                    }
                    AnswerRow(title: "Avant de compter", symbol: "bolt") { NumberEntry(title: "Avant de compter", value: $limit.burst, range: 0...100_000).frame(width: 90) }
                }
            }
        }
    }

    private func number(_ title: String, _ symbol: String, _ setting: Setting<Int?>, usually usual: Int, range: ClosedRange<Int>, unit: String? = nil) -> some View {
        AnswerRow(title: title, symbol: symbol) {
            // Beside the field: an empty one only shows what is usual.
            if let unit { Text(unit).font(.small).foregroundStyle(Theme.secondary) }
            NumberEntry(title: title, value: Binding { host[setting] } set: { host[setting] = $0 }, range: range, prompt: String(usual)).frame(width: 130)
        }
    }
}

extension LogLimit.Unit {
    fileprivate var title: String {
        switch self {
        case .second: "par seconde"
        case .minute: "par minute"
        case .hour: "par heure"
        case .day: "par jour"
        }
    }
}

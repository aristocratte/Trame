import ProxmoxKit
import SwiftUI

/// What is typed about a database, new or not.
nonisolated struct MetricDraft: Hashable {
    /// `nil` for a new one.
    let origin: MetricServer?
    var name: String
    var server: String
    /// `nil`: the usual one.
    var port: Int?
    var kind: MetricServer.Kind { didSet { if kind.title != oldValue.title { (packetSize, patience) = (nil, nil) } } }
    var packetSize: Int?
    var patience: Int?
    var token = ""

    init() { (origin, name, server, kind) = (nil, "", "", .influx(.init())) }

    init(_ origin: MetricServer) {
        (self.origin, name, server, port, kind, packetSize, patience) = (origin, origin.id, origin.server, origin.port, origin.kind, origin.packetSize, origin.patience)
    }

    var usualPort: Int {
        if case .influx(let influx) = kind { influx.transport == .udp ? 8089 : 8086 } else { 2003 }
    }

    /// By packets: nobody ever answers.
    var isBlind: Bool {
        switch kind {
        case .influx(let influx): influx.transport == .udp
        case .graphite(let graphite): !graphite.isTCP
        case .other: false
        }
    }

    var finished: MetricServer {
        var finished = MetricServer(origin?.id ?? name, server: server, port: port ?? usualPort, kind: kind)
        (finished.isOn, finished.packetSize, finished.patience) = (origin?.isOn ?? true, packetSize, patience)
        return finished
    }

    func nameCheck(besides taken: [String]) -> TypingCheck {
        if origin != nil { return .valid }
        return name.count == 1 ? .unfinished("Deux caractères au moins") : name.first?.isLetter == false ? .wrong("Une lettre d’abord") : .name(name, taken: taken)
    }

    var serverCheck: TypingCheck { server.isEmpty ? .empty : server.contains { $0.isWhitespace || "/".contains($0) } ? .wrong("Un nom ou une adresse, sans http://") : .valid }

    func isReady(besides taken: [String]) -> Bool { nameCheck(besides: taken) == .valid && serverCheck == .valid && (finished != origin || !token.isEmpty) }
}

/// A database the server sends its figures to.
struct MetricSheet: View {
    let desk: NotificationsDesk
    /// The names of the others.
    let taken: [String]
    @State var draft: MetricDraft

    var body: some View {
        SheetFrame(title: draft.origin.map { "Modifier \($0.id)" } ?? "Envoyer les mesures", symbol: "chart.xyaxis.line", confirmation: draft.origin == nil ? "Ajouter" : "Enregistrer", isReady: draft.isReady(besides: taken), width: 600) {
            desk.ask(from: .metrics(draft)) { [draft] parts throws(ProxmoxError) in
                if let origin = draft.origin { try await parts.notifications.change(origin, to: draft.finished, token: draft.token) } else { try await parts.notifications.add(draft.finished, token: draft.token) }
            }
        } content: {
            if draft.origin == nil {
                Field(title: "Vers") {
                    ChoiceGrid {
                        ForEach([MetricServer.Kind.influx(.init()), .graphite(.init())], id: \.title) { kind in
                            let isChosen = draft.kind.title == kind.title
                            ChoiceCard(title: kind.title, isSelected: isChosen) { if !isChosen { withAnimation(Motion.layout) { draft.kind = kind } } } picture: {
                                Image(systemName: kind.symbol).font(.system(size: 26)).foregroundStyle(isChosen ? Theme.accent : Theme.secondary)
                            }
                        }
                    }
                }
            }
            FieldGrid {
                if draft.origin == nil { Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.name, prompt: "maison", check: draft.nameCheck(besides: taken)) } }
                Field(title: "Serveur") { CheckedEntry(title: "Serveur", text: $draft.server, prompt: "influx.lan", check: draft.serverCheck) }
                Field(title: "Port") { NumberEntry(title: "Port", value: $draft.port, range: 1...65535, prompt: String(draft.usualPort)) }
                switch draft.kind {
                case .influx(let influx): InfluxFields(influx: Binding { influx } set: { draft.kind = .influx($0) }, token: $draft.token, isKept: draft.origin != nil)
                case .graphite(let graphite): GraphiteFields(graphite: Binding { graphite } set: { draft.kind = .graphite($0) })
                case .other: EmptyView()
                }
            }
            AdvancedFold {
                FieldGrid {
                    if case .influx(let influx) = draft.kind, influx.transport != .udp { InfluxOptions(influx: Binding { influx } set: { draft.kind = .influx($0) }) }
                    if draft.isBlind { Field(title: "Taille d’un paquet") { NumberEntry(title: "Taille d’un paquet", value: $draft.packetSize, unit: "octets", range: 512...65536, prompt: "1500") } } else {
                        Field(title: "Attendre au plus") { NumberEntry(title: "Attendre au plus", value: $draft.patience, unit: "s", range: 0...10, prompt: "1") }
                    }
                }
            }
        }
    }
}

private struct InfluxFields: View {
    @Binding var influx: MetricServer.Influx
    @Binding var token: String
    let isKept: Bool

    var body: some View {
        Field(title: "Par") { Segments(choices: MetricServer.Influx.Transport.allCases.map { Choice($0, $0.rawValue.uppercased()) }, selection: $influx.transport) }
        if influx.transport != .udp {
            Field(title: "Organisation") { TextEntry(title: "Organisation", text: $influx.organisation, prompt: "proxmox") }
            Field(title: "Base (bucket)") { TextEntry(title: "Base", text: $influx.bucket, prompt: "proxmox") }
            Field(title: "Jeton d’accès") { CheckedEntry(title: "Jeton d’accès", text: $token, prompt: isKept ? "Inchangé" : "Aucun", check: .valid, isSecret: true) }
        }
    }
}

private struct InfluxOptions: View {
    @Binding var influx: MetricServer.Influx

    var body: some View {
        if influx.transport == .https {
            Field(title: "Certificat") { Segments(choices: [Choice(true, "Vérifié"), Choice(false, "Accepté tel quel")], selection: $influx.checksCertificate) }
        }
        Field(title: "Chemin devant l’API") { TextEntry(title: "Chemin devant l’API", text: $influx.prefix, prompt: "Aucun") }
        Field(title: "Taille d’un envoi") { NumberEntry(title: "Taille d’un envoi", value: $influx.requestSize, unit: "octets", range: 1...1_000_000_000, prompt: "25000000") }
    }
}

private struct GraphiteFields: View {
    @Binding var graphite: MetricServer.Graphite

    var body: some View {
        Field(title: "Par") { Segments(choices: [Choice(false, "UDP"), Choice(true, "TCP")], selection: $graphite.isTCP) }
        Field(title: "Chemin des mesures") { TextEntry(title: "Chemin des mesures", text: $graphite.path, prompt: "proxmox") }
    }
}

nonisolated extension MetricServer.Kind {
    fileprivate var symbol: String { if case .graphite = self { "chart.line.uptrend.xyaxis" } else { "cylinder.split.1x2" } }
}

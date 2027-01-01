import ProxmoxKit
import SwiftUI

/// The time as a host has it, against that of this Mac.
struct ClockBlock: View {
    @State private var desk: SystemDesk<HostClock>
    @State private var isChoosing = false

    init(host: Host) { _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.clock(of: node) }) }

    var body: some View {
        DeskBlock(title: "Horloge", desk: desk) { clock in
            OptionGrid(minimum: 280) {
                FactRow(title: "Heure", symbol: "clock") {
                    TimelineView(.periodic(from: .now, by: 1)) { now in Text(now.date.addingTimeInterval(clock.lead).formatted(Self.time(in: clock.zone))) }
                }
                FactRow(title: "Fuseau", symbol: "globe.europe.africa") { Text(ZoneName(clock.zone).full) }
                FactRow(title: "Écart", symbol: "deskclock") { StateText(text: clock.difference, color: clock.isOff ? Theme.warning : Theme.good) }
            }
        } actions: { _ in
            Button("Changer de fuseau") { isChoosing = true }.buttonStyle(.secondary)
        }
        .sheet(isPresented: $isChoosing) {
            ZoneSheet(current: desk.reading.value?.zone ?? "") { zone in desk.ask { link, node throws(ProxmoxError) in try await link.set(zone: zone, of: node) } }
        }
    }

    private static func time(in zone: String) -> Date.FormatStyle {
        Date.FormatStyle(date: .omitted, time: .standard, locale: .french, timeZone: TimeZone(identifier: zone) ?? .current)
    }
}

nonisolated extension HostClock {
    /// Against this Mac.
    var difference: String {
        let seconds = abs(lead)
        if seconds < 2 { return "À l’heure de ce Mac" }
        return "\(Duration.seconds(seconds).coarse) \(lead > 0 ? "d’avance" : "de retard") sur ce Mac"
    }
}

/// `America/Argentina/Buenos_Aires` as people say it.
nonisolated struct ZoneName {
    let id: String
    init(_ id: String) { self.id = id }

    var city: String { (id.split(separator: "/").last.map(String.init) ?? id).replacing("_", with: " ") }

    /// `UTC+1` at this moment.
    var offset: String {
        guard let zone = TimeZone(identifier: id) else { return "" }
        let minutes = zone.secondsFromGMT() / 60
        return minutes == 0 ? "UTC" : "UTC\(minutes < 0 ? "−" : "+")\(abs(minutes) / 60)" + (abs(minutes) % 60 == 0 ? "" : String(format: ":%02d", abs(minutes) % 60))
    }

    var full: String { "\(city)   \(offset)" }

    /// Those a search finds, by city or by region. This Mac and the host come first.
    static func matching(_ text: String, before all: [String]) -> [ZoneName] {
        let first = all + [TimeZone.current.identifier, "UTC"]
        var seen: Set<String> = []
        return (first + TimeZone.knownTimeZoneIdentifiers).filter { !$0.isEmpty && seen.insert($0).inserted }.map(ZoneName.init)
            .filter { text.isEmpty ? first.contains($0.id) : $0.id.replacing("_", with: " ").localizedStandardContains(text) || TimeZone(identifier: $0.id)?.localizedName(for: .generic, locale: .french)?.localizedStandardContains(text) == true }
    }
}

private struct ZoneSheet: View {
    let current: String
    let choose: (String) -> Void
    @State private var text = ""
    @State private var zone: String

    init(current: String, choose: @escaping (String) -> Void) {
        (self.current, self.choose) = (current, choose)
        _zone = State(initialValue: current)
    }

    var body: some View {
        SheetFrame(title: "Fuseau horaire", symbol: "globe.europe.africa", confirmation: "Changer", isReady: zone != current, width: 480) {
            choose(zone)
        } content: {
            TextEntry(title: "Chercher une ville", text: $text, prompt: "Paris, Montréal, Tahiti")
            VStack(spacing: 8) {
                ForEach(ZoneName.matching(text, before: [zone, current]).prefix(5), id: \.id) { name in
                    ChoiceLine(title: name.city, detail: "\(name.id == TimeZone.current.identifier ? "Celui de ce Mac   " : "")\(name.offset)", isSelected: zone == name.id) { zone = name.id }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 5 * 48, alignment: .top)
        }
    }
}

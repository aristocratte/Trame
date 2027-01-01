import SwiftUI

/// `Europe/Paris`, found by region: there are four hundred of them.
struct TimezoneField: View {
    /// Empty: whatever the container has inside. `host`: that of its host.
    @Binding var zone: String
    @State private var isHovered = false

    private static let usual = [Choice("", "Inchangé"), Choice("host", "Celui de l’hôte")]

    var body: some View {
        Menu {
            Picker("Fuseau horaire", selection: $zone) {
                ForEach(Self.usual) { Text($0.title).tag($0.value) }
                let here = TimeZone.current.identifier
                if zone != here { Text(here).tag(here) }
                if !zone.isEmpty, zone != "host" { Text(zone).tag(zone) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            ForEach(TimezoneRegion.all, id: \.name) { region in
                Menu(region.name) {
                    ForEach(region.zones, id: \.self) { identifier in
                        Button(TimezoneRegion.city(of: identifier)) { zone = identifier }
                    }
                }
            }
        } label: {
            // The same face as `PickerField`, which has no submenus.
            HStack(spacing: 8) {
                Text(Self.usual.first { $0.value == zone }?.title ?? zone)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isHovered ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityLabel("Fuseau horaire")
    }
}

/// The zones of a part of the world.
nonisolated struct TimezoneRegion: Sendable {
    let name: String
    /// `Europe/Paris`, in order.
    let zones: [String]

    /// Those that belong nowhere, like `GMT`, are not names Proxmox takes.
    static let all: [TimezoneRegion] = Dictionary(grouping: TimeZone.knownTimeZoneIdentifiers.filter { $0.contains("/") }) { String($0.prefix { $0 != "/" }) }
        .map { TimezoneRegion(name: names[$0.key] ?? $0.key, zones: $0.value.sorted()) }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }

    /// `Argentina, Buenos Aires`, for `America/Argentina/Buenos_Aires`.
    static func city(of identifier: String) -> String {
        identifier.split(separator: "/").dropFirst().joined(separator: ", ").replacing("_", with: " ")
    }

    private static let names = [
        "Africa": "Afrique", "America": "Amérique", "Antarctica": "Antarctique", "Arctic": "Arctique", "Asia": "Asie", "Atlantic": "Atlantique",
        "Australia": "Australie", "Europe": "Europe", "Indian": "Océan Indien", "Pacific": "Pacifique",
    ]
}

import ProxmoxKit
import SwiftUI

/// Where the backups of a machine can go, and how full each place is.
struct StorageRooms: View {
    let storages: [Storage]

    var body: some View {
        Block(title: storages.count > 1 ? "Stockages" : "Stockage") {
            if storages.isEmpty {
                Text("Aucun n’accepte de sauvegardes").font(.text).foregroundStyle(Theme.warning)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 28)], spacing: 16) {
                ForEach(storages) { storage in
                    if let usage = storage.usage { RoomGauge(name: storage.name, room: "\(Amount.text(usage.free)) libres", usage: usage) }
                }
            }
        }
    }
}

/// A place that fills up: its name, what is left or taken there, and how full it is.
struct RoomGauge: View {
    let name: String
    let room: String
    let usage: Usage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name).font(.label).foregroundStyle(Theme.ink).truncationMode(.middle)
                Spacer()
                Text(room).font(.small).foregroundStyle(usage.fraction > 0.9 ? Theme.warning : Theme.secondary)
            }
            .lineLimit(1)
            .monospacedDigit()
            StorageGauge(usage: usage)
        }
        .accessibilityElement(children: .combine)
    }
}

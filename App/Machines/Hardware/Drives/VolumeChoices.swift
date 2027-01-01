import ProxmoxKit
import SwiftUI

/// The files of one kind on the storages a machine can reach, to choose one.
struct VolumeChoices: View {
    let session: ServerSession
    let storages: [Storage]
    let kind: Volume.Kind
    /// `Aucune image ISO sur ces stockages`
    let absence: String
    /// `local:iso/debian.iso`
    @Binding var selection: Volume.ID

    @State private var volumes: Reading<[Volume]> = .pending
    @State private var search = ""

    var body: some View {
        ReadingView(reading: volumes) { volumes in
            if volumes.isEmpty {
                EmptyLine(symbol: "opticaldisc", text: absence)
            } else {
                VStack(spacing: 6) {
                    if volumes.count > 8 { TextEntry(title: "Filtrer", text: $search, prompt: "Filtrer") }
                    ForEach(volumes.filter { search.isEmpty || $0.name.localizedStandardContains(search) }) { volume in
                        ChoiceLine(title: volume.name, detail: detail(of: volume), isSelected: selection == volume.id) { selection = volume.id }
                    }
                }
            }
        }
        .task { volumes = await read() }
    }

    private func detail(of volume: Volume) -> String {
        let size = Amount.text(volume.size)
        return storages.count > 1 ? "\(volume.id.prefix { $0 != ":" })   \(size)" : size
    }

    private func read() async -> Reading<[Volume]> {
        var found: [Volume] = []
        do {
            for storage in storages { found += try await session.link.volumes(on: storage).filter { $0.kind == kind } }
        } catch {
            return .failed(error.explanation)
        }
        return .ready(found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
    }
}

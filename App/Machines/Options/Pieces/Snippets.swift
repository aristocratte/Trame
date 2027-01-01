import ProxmoxKit
import SwiftUI

extension ServerSession {
    /// Small files somebody has put on the host: scripts, parts of a cloud-init configuration.
    func snippets(for machine: Machine) async -> [Volume.ID] {
        var found: [Volume.ID] = []
        for storage in snapshot?.storages(within: machine, for: .snippet) ?? [] {
            found += ((try? await link.volumes(on: storage)) ?? []).filter { $0.kind == .snippet }.map(\.id)
        }
        return found.sorted()
    }
}

/// A row to choose one of these files, or none.
struct SnippetRow: View {
    let entry: OptionEntry
    @Binding var selection: String
    let snippets: [Volume.ID]

    init(_ entry: OptionEntry, selection: Binding<String>, among snippets: [Volume.ID]) {
        self.entry = entry
        _selection = selection
        self.snippets = snippets
    }

    var body: some View {
        // The one in use may be on a storage that does not answer.
        let files = selection.isEmpty || snippets.contains(selection) ? snippets : [selection] + snippets
        if files.isEmpty {
            OptionRow(entry) { Text("Aucun extrait sur l’hôte").font(.text).foregroundStyle(Theme.secondary) }
        } else {
            PickerRow(entry, selection: $selection, choices: [Choice("", "Aucun")] + files.map { Choice($0, SnippetName($0).file) })
        }
    }
}

/// `home-lab-110-user.yaml` on `local`, for `local:snippets/home-lab-110-user.yaml`.
nonisolated struct SnippetName {
    let file: String
    let storage: String

    init(_ volume: Volume.ID) {
        let halves = volume.split(separator: ":", maxSplits: 1).map(String.init)
        storage = halves.count > 1 ? halves[0] : ""
        file = halves.last?.split(separator: "/").last.map(String.init) ?? volume
    }
}

import SwiftUI

/// What is still lacking, or what is about to be made. It goes along with the three sections.
struct CreationBar: View {
    let draft: NewMachine
    let gap: DraftGap?
    /// Leads to what is lacking.
    let show: (DraftPlace) -> Void
    let create: () -> Void

    var body: some View {
        FloatingBar {
            Group {
                if let gap {
                    if let place = gap.place {
                        Button { show(place) } label: { words(gap.words) }.buttonStyle(.plain)
                    } else {
                        words(gap.words)
                    }
                } else {
                    HStack(spacing: 12) {
                        Text(draft.name).truncationMode(.middle)
                        Text(draft.share.joined(separator: "   ")).foregroundStyle(Theme.secondary).layoutPriority(1)
                    }
                }
            }
            .transition(.opacity)
            Color.clear.frame(width: 24, height: 1)
            Button("Créer", action: create)
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .disabled(gap != nil)
        }
        .animation(Motion.state, value: gap)
    }

    private func words(_ words: String) -> some View {
        HStack(spacing: 10) {
            Circle().strokeBorder(Theme.warning, lineWidth: 1.5).frame(width: 8, height: 8)
            Text(words).contentTransition(.opacity)
        }
        .contentShape(.rect)
    }
}

/// What keeps a machine from being made.
nonisolated struct DraftGap: Equatable, Sendable {
    let words: String
    /// `nil` for a field that shows it itself, on the section that is open.
    let place: DraftPlace?
}

extension NewMachine {
    /// `2 cœurs`, `1 Go`, `8 Go sur local-lvm`: what it will take.
    var share: [String] {
        let threads = Int(machine.limits.cores)
        let disk = file.configuration.mainDisk(in: kind)
        return [
            threads > 0 ? Self.words(HostGood.threads(by: 1).figure(Double(threads))) : "Tous les cœurs",
            Self.words(MemoryText.exact(file[.memory])),
            disk.map { $0.isCopy ? "Disque sur \($0.request.storage)" : "\(Self.words(MemoryText.exact($0.request.bytes))) sur \($0.request.storage)" },
        ].compactMap(\.self)
    }

    private static func words(_ figure: (number: String, unit: String)) -> String { "\(figure.number)\u{00A0}\(figure.unit)" }
}

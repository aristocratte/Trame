import ProxmoxKit
import SwiftUI

/// What a disk is held to, reading and writing. Empty: as fast as it goes.
struct SpeedLimits: View {
    @Binding var draft: PartDraft

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Color.clear.frame(width: 1, height: 1)
                heading("Débit")
                heading("En pointe")
                heading("Opérations")
                heading("En pointe")
            }
            row("Lecture", [.reads, .readBursts, .readOperations, .readOperationBursts])
            row("Écriture", [.writes, .writeBursts, .writeOperations, .writeOperationBursts])
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.small)
            .foregroundStyle(Theme.secondary)
            .padding(.leading, 2)
    }

    private func row(_ title: String, _ limits: [DiskLimit]) -> some View {
        GridRow {
            Text(title)
                .font(.label)
                .foregroundStyle(Theme.ink)
                .frame(width: 72, alignment: .leading)
            ForEach(limits, id: \.self) { limit in
                NumberEntry(title: "\(title), \(limit.name)", value: $draft.setting { .limit(limit, of: $0) }, unit: limit.unit, prompt: "Illimité")
            }
        }
    }
}

extension DiskLimit {
    fileprivate var unit: String {
        switch self {
        case .reads, .writes, .readBursts, .writeBursts: "Mo/s"
        case .readOperations, .writeOperations, .readOperationBursts, .writeOperationBursts: "op/s"
        }
    }

    fileprivate var name: String {
        switch self {
        case .reads, .writes: "débit"
        case .readBursts, .writeBursts: "débit en pointe"
        case .readOperations, .writeOperations: "opérations"
        case .readOperationBursts, .writeOperationBursts: "opérations en pointe"
        }
    }
}

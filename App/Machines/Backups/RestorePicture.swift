import SwiftUI

/// Where a backup goes: into the machine that is there, or into another one beside it.
struct RestorePicture: View {
    /// What stands for the machine.
    let symbol: String
    let makesAnother: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "archivebox", side: 32)
            Image(systemName: "arrow.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondary)
            if makesAnother {
                machine(isNew: true)
                machine(isNew: false)
            } else {
                // The one that was there goes away behind.
                machine(isNew: false)
                    .overlay { machine(isNew: true).offset(x: -6, y: 6) }
                    .padding(.leading, 6)
            }
        }
    }

    private func machine(isNew: Bool) -> some View {
        IconTile(symbol: symbol, tint: isNew ? Theme.accent : nil, side: 32)
    }
}

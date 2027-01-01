import SwiftUI

/// The five ways to use the server's memory between a machine and its disk.
struct CacheCards: View {
    /// As Proxmox writes it.
    @Binding var selection: String

    var body: some View {
        ChoiceGrid {
            ForEach(CacheMode.allCases) { mode in
                ChoiceCard(title: mode.title, detail: mode.rawValue, isSelected: selection == mode.rawValue) {
                    selection = mode.rawValue
                } picture: {
                    VStack(spacing: 12) {
                        lane("memorychip", share: mode.inMemory, color: Metric.memory.color)
                        lane("internaldrive", share: mode.onDisk, color: mode == .unsafe ? Theme.danger : Metric.disk.color)
                    }
                    .padding(.horizontal, 14)
                }
                .help(mode.explanation)
            }
        }
    }

    private func lane(_ symbol: String, share: Double, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(share > 0 ? color : Theme.muted)
                .frame(width: 18)
            Ticks(share: share, color: color, height: 13)
        }
    }
}

import SwiftUI

/// One fact about a machine. It leads to where that is set, when it can be.
struct PropertyRow<Value: View>: View {
    let title: String
    let symbol: String
    /// Where Proxmox writes it. Their change, or their wait for a restart, shows next to the value.
    var options: [String] = []
    var open: (() -> Void)?
    @ViewBuilder let value: Value
    @State private var isHovered = false
    @Environment(MachineFile.self) private var file

    var body: some View {
        if let open {
            Button(action: open) {
                HStack(spacing: 6) {
                    fact
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(isHovered ? Theme.ink : Theme.muted)
                }
                .padding(.horizontal, 8)
                .background(isHovered ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
            .padding(.horizontal, -8)
        } else {
            fact
        }
    }

    private var fact: some View {
        FactRow(title: title, symbol: symbol) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                value.fixedSize(horizontal: false, vertical: true)
                if let marked = options.first(where: file.edited.contains) ?? options.first(where: file.waiting.contains) { ChangeMark(option: marked) }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 5)
        }
    }
}

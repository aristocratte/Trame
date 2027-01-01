import ProxmoxKit
import SwiftUI

/// What a network card is plugged into.
struct BridgeCards: View {
    /// `nil` until the server has said it.
    let bridges: [HostOffer.Bridge]?
    /// What is at the other end of the cable.
    let machine: Machine
    /// By name.
    @Binding var selection: String

    var body: some View {
        if let bridges, !offered(bridges).isEmpty {
            ChoiceGrid(minimum: 150) {
                ForEach(offered(bridges)) { bridge in
                    let isSelected = bridge.name == selection
                    ChoiceCard(title: bridge.name, detail: bridge.comment ?? bridge.address ?? "Sans adresse", isSelected: isSelected) {
                        selection = bridge.name
                    } picture: {
                        BridgePicture(holdsServer: bridge.address != nil, symbol: isSelected ? machine.symbol : nil)
                    }
                    .help([bridge.address, bridge.comment].compactMap(\.self).joined(separator: "\n"))
                }
            }
        } else {
            // The account may not be allowed to list them.
            TextEntry(title: "Pont", text: $selection, prompt: "vmbr0")
        }
    }

    /// With the one it is on, even if the server does not list it.
    private func offered(_ bridges: [HostOffer.Bridge]) -> [HostOffer.Bridge] {
        selection.isEmpty || bridges.contains { $0.name == selection } ? bridges : bridges + [.init(name: selection, address: nil, comment: nil)]
    }
}

/// A row of sockets: the server is on it when it has an address there, and the machine when it is chosen.
private struct BridgePicture: View {
    let holdsServer: Bool
    let symbol: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 34) {
                plug("server.rack", isIn: holdsServer, color: Theme.secondary)
                plug(symbol ?? "display", isIn: symbol != nil, color: Metric.network.color)
            }
            HStack(spacing: 7) {
                ForEach(0..<7, id: \.self) { socket in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(socket == 1 && holdsServer ? Theme.secondary : socket == 5 && symbol != nil ? Metric.network.color : Theme.track)
                        .frame(width: 8, height: 8)
                }
            }
            .padding(7)
            .background(Theme.control, in: .rect(cornerRadius: 7))
        }
        .animation(Motion.state, value: symbol)
    }

    private func plug(_ symbol: String, isIn: Bool, color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(height: 16)
            Rectangle().frame(width: 2, height: 13)
        }
        .foregroundStyle(color)
        .frame(width: 26)
        .opacity(isIn ? 1 : 0)
    }
}

import SwiftUI

/// Where a container gets its address from, and the address itself when it is fixed.
struct AddressingField: View {
    @Binding var addressing: Addressing
    /// That of the bridge, whose network the address most likely belongs to.
    var neighbour: String?

    var body: some View {
        let isFour = addressing.version == .four
        Field(title: isFour ? "IPv4" : "IPv6") {
            VStack(alignment: .leading, spacing: 10) {
                Segments(choices: choices, selection: $addressing.mode)
                if addressing.mode == .fixed {
                    CheckedEntry(title: "Adresse", text: $addressing.address, prompt: isFour ? example : "2001:db8::74/64", check: addressing.version.check(address: addressing.address))
                    VStack(alignment: .leading, spacing: 6) {
                        CheckedEntry(title: "Passerelle", text: $addressing.gateway, prompt: "Passerelle", check: addressing.version.check(host: addressing.gateway))
                        if addressing.hasDistantGateway {
                            Text("Hors du réseau de cette adresse")
                                .font(.small)
                                .foregroundStyle(Theme.warning)
                        }
                    }
                }
            }
        }
    }

    private var choices: [Choice<Addressing.Mode>] {
        addressing.version == .four
            ? [Choice(.dhcp, "DHCP"), Choice(.fixed, "Fixe"), Choice(.none, "Aucune")]
            : [Choice(.dhcp, "DHCP"), Choice(.automatic, "SLAAC"), Choice(.fixed, "Fixe"), Choice(.none, "Aucune")]
    }

    /// `192.168.1.74/24` on a bridge that is `192.168.1.125/24`.
    private var example: String {
        guard let neighbour, let length = neighbour.split(separator: "/").last, let start = neighbour.lastIndex(of: ".") else { return "192.168.1.74/24" }
        return "\(neighbour[...start])74/\(length)"
    }
}

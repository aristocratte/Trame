import SwiftUI

/// The protocol and the ports, for what has no name.
struct OwnPorts: View {
    @Binding var draft: RuleDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Segments(choices: RuleDraft.Transport.allCases.map { Choice($0, $0.title) }, selection: $draft.transport)
                Group {
                    if draft.transport == .other {
                        CheckedEntry(
                            title: "Protocole", text: $draft.otherTransport, prompt: "gre, sctp, 47…",
                            fault: draft.otherTransport.isEmpty ? nil : Fault.found { () throws(Fault) in _ = try draft.checkedTransport() }
                        )
                    } else {
                        detail
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if draft.transport == .other { detail }
        }
    }

    @ViewBuilder private var detail: some View {
        if draft.hasMessages {
            PickerField(title: "Message ICMP", selection: $draft.message, choices: MessageKind.choices(inVersion6: draft.transport == .other))
        } else if draft.hasPorts {
            CheckedEntry(
                title: "Ports", text: $draft.ports, prompt: "Tous, ou 80,443 ou 8000:8100",
                fault: Fault.found { () throws(Fault) in _ = try PortText.checked(draft.ports) }
            )
        }
    }
}

extension RuleDraft.Transport {
    fileprivate var title: String {
        switch self {
        case .tcp: "TCP"
        case .udp: "UDP"
        case .icmp: "ICMP"
        case .all: "Tous"
        case .other: "Autre"
        }
    }
}

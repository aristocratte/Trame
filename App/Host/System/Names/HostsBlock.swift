import ProxmoxKit
import SwiftUI

/// The file `/etc/hosts`: names the host knows without asking anyone.
struct HostsBlock: View {
    let host: Host
    @State private var desk: SystemDesk<HostsFile>
    /// What is typed, over what was read.
    @State private var edited: Edited<(text: String, known: HostsFile)>?

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.hostsFile(of: node) })
    }

    var body: some View {
        DeskBlock(title: "Fichier hosts", desk: desk) { file in
            FileText(text: file.text.trimmingCharacters(in: .newlines))
        } actions: { file in
            Button("Modifier") { edited = Edited((file.text, file)) }.buttonStyle(.secondary)
        }
        .sheet(item: $edited) { edited in
            HostsFileSheet(host: host.id, text: edited.value.text) { typed in
                // What has been read again meanwhile is what the next attempt goes over.
                desk.ask(correct: { self.edited = Edited((typed, desk.reading.value ?? edited.value.known)) }) { link, node throws(ProxmoxError) in try await link.write(hostsFile: typed, of: node, over: edited.value.known) }
            }
        }
    }
}

/// What is wrong with a hosts file.
nonisolated struct HostsCheck {
    /// Proxmox would not take it.
    let faults: [String]
    /// It would, and would not start any more.
    let danger: String?

    init(_ text: String, of host: Node.ID) {
        faults = HostsFile.faults(in: text).map { fault in
            let reason = switch fault.reason {
            case .notAnAddress(let word): "« \(word) » n’est pas une adresse"
            case .notAName(let word): "« \(word) » n’est pas un nom"
            case .nameless: "il manque le nom"
            }
            return "Ligne \(fault.line)\u{00A0}: \(reason)"
        }
        danger = switch HostsFile.address(of: host, in: text) {
        case nil: "\(host) n’a plus d’adresse\u{00A0}: au prochain démarrage, Proxmox ne se lancerait plus et vous perdriez la main sur le serveur."
        case let address? where address.hasPrefix("127.") || address == "::1": "\(host) doit avoir son adresse sur le réseau, pas \(address)\u{00A0}: au prochain démarrage, Proxmox ne se lancerait plus et vous perdriez la main sur le serveur."
        default: nil
        }
    }
}

private struct HostsFileSheet: View {
    let host: Node.ID
    @State var text: String
    let save: (String) -> Void
    @FocusState private var isFocused: Bool

    init(host: Node.ID, text: String, save: @escaping (String) -> Void) {
        (self.host, self.save) = (host, save)
        _text = State(initialValue: text)
    }

    var body: some View {
        let check = HostsCheck(text, of: host)
        SheetFrame(title: "Fichier hosts", symbol: "doc.text", confirmation: check.danger == nil ? "Enregistrer" : "Enregistrer quand même", isReady: check.faults.isEmpty, isDangerous: check.danger != nil, width: 640) {
            save(text)
        } content: {
            TextEditor(text: $text)
                .font(.code)
                .lineSpacing(3)
                .autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .padding(10)
                .frame(height: 280)
                .modifier(EntrySurface(isFocused: isFocused, isRefused: false))
                .accessibilityLabel("Fichier hosts")
            ForEach((check.danger.map { [$0] } ?? []) + check.faults, id: \.self) { Explanation(text: $0) }
        }
    }
}

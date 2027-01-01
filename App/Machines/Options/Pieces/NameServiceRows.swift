import ProxmoxKit
import SwiftUI

/// Where the machine looks up names. A container is told by Proxmox, a virtual machine by cloud-init.
struct NameServiceRows: View {
    let file: MachineFile

    private static let servers = OptionEntry(.nameserver, "Serveurs DNS", "server.rack", keywords: "nameserver dns résolution cloud-init")
    private static let domain = OptionEntry(.searchDomain, "Domaine DNS", "at", keywords: "searchdomain dns domain domaine de recherche cloud-init")

    static let entries = [servers, domain]

    var body: some View {
        GuardedRow(Self.servers, .nameserver, in: file, prompt: "Ceux de l’hôte", rule: .addresses)
        GuardedRow(Self.domain, .searchDomain, in: file, prompt: "Celui de l’hôte", rule: .domains)
    }
}

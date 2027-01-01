import AppKit
import ProxmoxKit
import SwiftUI

/// The versions of what Proxmox is made of: those people ask for first, and all of them to paste in a question.
struct VersionsBlock: View {
    let software: HostSoftware
    @State private var isCopied = false

    var body: some View {
        Block(title: "Versions installées") {
            VStack(alignment: .leading, spacing: 10) {
                OptionGrid(minimum: 260) {
                    if let kernel = software.runningKernel { FactRow(title: "Noyau", symbol: "cpu") { Text(kernel) } }
                    ForEach(main, id: \.title) { fact in FactRow(title: fact.title, symbol: fact.symbol) { Text(fact.version) } }
                }
                AdvancedFold { FileText(text: software.report) }
            }
        } actions: {
            Button {
                NSPasteboard.general.clearContents()
                isCopied = NSPasteboard.general.setString(software.report, forType: .string)
            } label: { Label(isCopied ? "Copié" : "Tout copier", systemImage: isCopied ? "checkmark" : "square.on.square") }
                .buttonStyle(.secondary)
                .task(id: isCopied) { if isCopied, (try? await Task.sleep(for: .seconds(1.4))) != nil { isCopied = false } }
        }
    }

    private var main: [(title: String, symbol: String, version: String)] {
        [("pve-manager", "Proxmox VE", "server.rack"), ("pve-qemu-kvm", "QEMU", "desktopcomputer"), ("lxc-pve", "LXC", "shippingbox"), ("zfsutils-linux", "ZFS", "internaldrive"), ("ceph", "Ceph", "circle.hexagongrid")]
            .compactMap { name, title, symbol in software.components.first { $0.name == name }?.version.map { (title, symbol, $0.short) } }
    }
}

import SwiftUI
import UniformTypeIdentifiers

/// A certificate somebody has already, pasted or taken from its files.
struct OwnCertificateSheet: View {
    @State var chain: String
    @State var key: String
    /// The key that is there can stay when only the certificate is new.
    let canKeepKey: Bool
    let install: (_ chain: String, _ key: String) -> Void

    var body: some View {
        SheetFrame(title: "Mettre mon certificat", symbol: "checkmark.seal", confirmation: "Mettre en place", isReady: isReady, width: 600) {
            install(chain, key)
        } content: {
            PEMField(title: "Certificat, puis sa chaîne", text: $chain, prompt: "-----BEGIN CERTIFICATE-----", fault: chain.isEmpty || PEM.isCertificate(chain) ? nil : "Ce n’est pas un certificat au format PEM")
            PEMField(title: "Clé privée", text: $key, prompt: canKeepKey ? "La même qu’avant" : "-----BEGIN PRIVATE KEY-----", fault: key.isEmpty || PEM.isKey(key) ? nil : "Ce n’est pas une clé privée au format PEM, sans mot de passe")
            Consequence(text: "Trame demandera aussitôt de reconnaître ce certificat.")
        }
    }

    private var isReady: Bool { PEM.isCertificate(chain) && (PEM.isKey(key) || key.isEmpty && canKeepKey) }
}

/// Blocks of base 64 between two lines that say what they are.
nonisolated enum PEM {
    static func isCertificate(_ text: String) -> Bool { text.contains(/-----BEGIN CERTIFICATE-----[A-Za-z0-9+\/=\s]+-----END CERTIFICATE-----/) }
    /// Proxmox could not open one behind a password.
    static func isKey(_ text: String) -> Bool { text.contains(/-----BEGIN ((RSA|EC) )?PRIVATE KEY-----[A-Za-z0-9+\/=\s]+-----END ((RSA|EC) )?PRIVATE KEY-----/) }
}

private struct PEMField: View {
    let title: String
    @Binding var text: String
    let prompt: String
    let fault: String?
    @State private var isChoosing = false

    var body: some View {
        Field(title: title) {
            HStack(alignment: .top, spacing: 8) {
                ParagraphEntry(title: title, text: $text, prompt: prompt, lines: 3...6)
                IconButton(symbol: "folder", title: "Prendre dans un fichier") { isChoosing = true }
            }
            if let fault { Text(fault).font(.small).foregroundStyle(Theme.danger) }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.data]) { chosen in
            guard let file = try? chosen.get() else { return }
            let isOpen = file.startAccessingSecurityScopedResource()
            defer { if isOpen { file.stopAccessingSecurityScopedResource() } }
            // A chain is a few kilobytes: what is larger is something else.
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 200_000, let read = try? String(contentsOf: file, encoding: .utf8) { text = read }
        }
    }
}

import AppKit
import ProxmoxKit
import SwiftUI

/// How the machine was set up when it was backed up, as Proxmox wrote it.
struct HeldConfigurationSheet: View {
    let session: ServerSession
    let backup: MachineFile.Backup

    @State private var text: Reading<String> = .pending
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "doc.text", side: 34)
                Text(["Configuration", backup.volume.createdAt.map { "du \($0.precise)" }].compactMap(\.self).joined(separator: " "))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let text = text.value {
                    Button("Copier") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    .buttonStyle(.secondary)
                }
                IconButton(symbol: "xmark", title: "Fermer", isFilled: false) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)
            Group {
                switch text {
                case .pending: Color.clear.frame(height: 120)
                case .ready(let text):
                    UpTo(height: 460) {
                        ScrollView {
                            Text(Self.toned(text))
                                .font(.code)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
                case .failed(let reason): Explanation(text: reason)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 640)
        .background(Theme.block)
        .presentationBackground(Theme.block)
        .task { await read() }
    }

    private func read() async {
        do { text = .ready(try await session.link.configuration(in: backup.volume.id, on: backup.storage.node)) } catch { text = .failed(error.explanation) }
    }

    /// The values of the options stand out from their names, and from the comments.
    private static func toned(_ text: String) -> AttributedString {
        text.split(separator: "\n", omittingEmptySubsequences: false).reduce(into: AttributedString()) { whole, line in
            if !whole.characters.isEmpty { whole += AttributedString("\n") }
            let isComment = line.hasPrefix("#")
            var name = AttributedString(isComment ? line : line.prefix { $0 != ":" })
            var value = AttributedString(isComment ? "" : line.drop { $0 != ":" })
            name.foregroundColor = Theme.secondary
            value.foregroundColor = Theme.ink
            whole += name + value
        }
    }
}

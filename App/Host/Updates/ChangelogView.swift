import ProxmoxKit
import SwiftUI

/// What has changed in a package since the one that is installed, in the words of its authors.
struct ChangelogView: View {
    let reading: Reading<Changelog>

    var body: some View {
        UpTo(height: 340) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch reading {
                    case .pending: Text("Lecture…").foregroundStyle(Theme.secondary)
                    case .failed(let reason): Explanation(text: reason)
                    case .ready(let changelog):
                        if changelog.entries.isEmpty { Text("Rien n’a changé\u{00A0}: le même paquet, construit à nouveau").foregroundStyle(Theme.secondary) }
                        ForEach(changelog.entries, id: \.version) { entry($0) }
                    }
                }
                .font(.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
    }

    private func entry(_ entry: Changelog.Entry) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Text(entry.version.short).font(.label).foregroundStyle(Theme.ink)
                if let date = entry.date { Text(date.inFull).foregroundStyle(Theme.secondary) }
            }
            ForEach(entry.changes.indices, id: \.self) { index in
                let change = entry.changes[index]
                Text(change.text)
                    .foregroundStyle(change.depth == 0 ? Theme.ink : Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Double(change.depth) * 16)
            }
        }
    }
}

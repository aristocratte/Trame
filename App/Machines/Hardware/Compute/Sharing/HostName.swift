import SwiftUI

/// Whose processor or memory a bar shows.
struct HostName: View {
    let name: String
    let detail: String?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "server.rack")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(name).foregroundStyle(Theme.ink)
            if let detail { Text(detail).foregroundStyle(Theme.secondary) }
        }
        .font(.text)
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

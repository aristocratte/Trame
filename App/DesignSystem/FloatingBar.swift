import SwiftUI

/// What floats above a page until it is settled, at its bottom: what is changed and not sent, what is about to be made. The only thing that casts a shadow.
struct FloatingBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .font(.label)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Theme.ink)
            .padding(.leading, 18)
            .padding(.trailing, 9)
            .padding(.vertical, 9)
            .background(Theme.control, in: .rect(cornerRadius: Radius.block))
            .shadow(color: .black.opacity(0.35), radius: 22, y: 8)
            .padding(.horizontal, Spacing.page)
            .padding(.bottom, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

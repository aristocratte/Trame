import SwiftUI

/// The frame of a sheet that goes on after its button is pressed: `SheetFrame` closes there.
struct StepFrame<Content: View, Buttons: View>: View {
    let title: String
    let symbol: String
    var tint: Color?
    /// `nil` where there is nothing to go back to, or while something is under way whose outcome has to be read.
    let close: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, tint: tint, side: 34)
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .contentTransition(.opacity)
                Spacer()
                if let close {
                    // Escape closes it whatever its buttons are.
                    IconButton(symbol: "xmark", title: "Fermer", isFilled: false, action: close).keyboardShortcut(.cancelAction)
                }
            }
            .padding(.top, 18)
            .padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 20) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) { buttons }
                .padding(.vertical, 20)
        }
        .padding(.horizontal, 20)
        .frame(width: 500)
        .background(Theme.block)
        .presentationBackground(Theme.block)
        .interactiveDismissDisabled(close == nil)
    }
}

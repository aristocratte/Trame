import SwiftUI

/// The one thing to press on a page: as wide as the fields above it, and as tall.
struct WideButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View { Face(isPrimary: isPrimary, configuration: configuration) }

    private struct Face: View {
        let isPrimary: Bool
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(!isEnabled ? Theme.muted : isPrimary ? Theme.onAccent : Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(ground, in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
                .scaleEffect(configuration.isPressed ? 0.99 : 1)
                .animation(Motion.hover, value: isHovered)
                .animation(Motion.hover, value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }

        private var ground: Color {
            guard isEnabled else { return Theme.control }
            return isPrimary ? (isHovered ? Theme.accentHover : Theme.accent) : isHovered ? Theme.controlHover : Theme.control
        }
    }
}

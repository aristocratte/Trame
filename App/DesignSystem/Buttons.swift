import AppKit
import SwiftUI

struct ActionButtonStyle: ButtonStyle {
    enum Kind {
        /// The one thing to do here. Never two side by side.
        case primary
        case secondary
        /// Plain words until the pointer comes.
        case quiet
        /// Something that is lost for good.
        case danger
    }

    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        Face(kind: kind, configuration: configuration)
    }

    private struct Face: View {
        let kind: Kind
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .labelStyle(TightLabelStyle())
                .font(.label)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(foreground)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(background, in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(Motion.hover, value: isHovered)
                .animation(Motion.hover, value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }

        private var foreground: Color {
            guard isEnabled else { return Theme.muted }
            return switch kind {
            case .primary: Theme.onAccent
            case .secondary: Theme.ink
            case .quiet: isHovered ? Theme.ink : Theme.secondary
            case .danger: Theme.onDanger
            }
        }

        private var background: Color {
            guard isEnabled else { return kind == .quiet ? .clear : Theme.control }
            return switch kind {
            case .primary: isHovered ? Theme.accentHover : Theme.accent
            case .secondary: isHovered ? Theme.controlHover : Theme.control
            case .quiet: isHovered ? Theme.control : .clear
            case .danger: isHovered ? Theme.danger.mix(with: Theme.ink, by: 0.15) : Theme.danger
            }
        }
    }
}

private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon.font(.system(size: 12, weight: .medium))
            configuration.title
        }
    }
}

extension ButtonStyle where Self == ActionButtonStyle {
    static var primary: ActionButtonStyle { .init(kind: .primary) }
    static var secondary: ActionButtonStyle { .init(kind: .secondary) }
    static var quiet: ActionButtonStyle { .init(kind: .quiet) }
    static var danger: ActionButtonStyle { .init(kind: .danger) }
}

/// A symbol to press. Its name shows when the pointer rests on it.
struct IconButton: View {
    let symbol: String
    let title: String
    var isFilled = true
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).modifier(IconFace(isFilled: isFilled, isHovered: isHovered))
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A symbol that opens a menu: the usual « … ».
struct IconMenu<Items: View>: View {
    var symbol = "ellipsis"
    let title: String
    @ViewBuilder let items: Items
    @State private var isHovered = false

    var body: some View {
        Menu { items } label: {
            Image(systemName: symbol).modifier(IconFace(isFilled: true, isHovered: isHovered))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .help(title)
        .accessibilityLabel(title)
    }
}

struct IconFace: ViewModifier {
    let isFilled: Bool
    let isHovered: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(!isEnabled ? Theme.muted : isHovered ? Theme.ink : Theme.secondary)
            .frame(width: 30, height: 30)
            .background(isHovered && isEnabled ? Theme.controlHover : isFilled ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
    }
}

/// A button for something that cannot be taken back: it asks once.
struct ConfirmButton<Label: View>: View {
    let question: String
    /// What will be lost, when that is not obvious.
    var consequence: String?
    let confirmation: String
    let perform: () -> Void
    @ViewBuilder let label: Label

    @State private var isAsking = false

    var body: some View {
        Button { isAsking = true } label: { label }
            .popover(isPresented: $isAsking, arrowEdge: .bottom) {
                Confirmation(question: question, consequence: consequence, confirmation: confirmation, perform: perform)
            }
    }
}

/// The question itself, for a command that comes from a menu: attach it with `popover`.
struct Confirmation: View {
    let question: String
    var consequence: String?
    let confirmation: String
    let perform: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(question)
                    .font(.blockTitle)
                    .foregroundStyle(Theme.ink)
                if let consequence {
                    Text(consequence)
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Annuler") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(confirmation) {
                    dismiss()
                    perform()
                }
                .buttonStyle(.danger)
                .keyboardShortcut(.defaultAction)
            }
        }
        // A popover inherits from the row it opens on.
        .lineLimit(nil)
        .padding(18)
        .frame(maxWidth: 340, alignment: .leading)
    }
}

/// Something people paste elsewhere.
struct CopyButton: View {
    let text: String
    @State private var isCopied = false
    @State private var isHovered = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            isCopied = NSPasteboard.general.setString(text, forType: .string)
        } label: {
            HStack(spacing: 6) {
                Text(text)
                    .font(.text)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Image(systemName: isCopied ? "checkmark" : "square.on.square")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isHovered || isCopied ? Theme.ink : Theme.muted)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 13)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Copier")
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(1.4))
            isCopied = false
        }
    }
}

/// The one way to add something to a list, at the end of its title.
struct AddMenu<Items: View>: View {
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: { Label("Ajouter", systemImage: "plus") }
            .menuStyle(.button)
            .buttonStyle(.secondary)
            .menuIndicator(.hidden)
            .fixedSize()
    }
}

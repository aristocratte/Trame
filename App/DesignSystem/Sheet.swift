import SwiftUI

/// A window over the page, for something that takes several answers. Show it with `.sheet`.
struct SheetFrame<Content: View, Aside: View>: View {
    let title: String
    let symbol: String
    /// `nil` where there is nothing to decide: it is read, then closed.
    let confirmation: String?
    var isReady = true
    var isDangerous = false
    var width = 560.0
    let confirm: () -> Void
    @ViewBuilder let content: Content
    /// At the other end of the buttons: what can be done instead.
    @ViewBuilder let aside: Aside
    @State private var holdsRefusedEntry = false
    @State private var latest = LatestConfirmation()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = latest.confirm = confirm
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, side: 34)
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                IconButton(symbol: "xmark", title: "Fermer", isFilled: false) { dismiss() }
                    .keyboardShortcut(confirmation == nil ? .cancelAction : nil)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)
            ScrollViewReader { proxy in
                UpTo(height: 560) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) { content }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .environment(\.sheetScroll, proxy)
                .onPreferenceChange(RefusedEntry.self) { holdsRefusedEntry = $0 }
            }
            HStack(spacing: 8) {
                aside
                Spacer()
                if let confirmation {
                    Button("Annuler") { dismiss() }
                        .buttonStyle(.secondary)
                        .keyboardShortcut(.cancelAction)
                    Button(confirmation) {
                        dismiss()
                        latest.confirm()
                    }
                    .buttonStyle(ActionButtonStyle(kind: isDangerous ? .danger : .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isReady || holdsRefusedEntry)
                } else {
                    Button("Fermer") { dismiss() }
                        .buttonStyle(.secondary)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .frame(width: width)
        .background(Theme.block)
        .presentationBackground(Theme.block)
    }
}

extension SheetFrame where Aside == EmptyView {
    init(
        title: String, symbol: String, confirmation: String, isReady: Bool = true, isDangerous: Bool = false, width: Double = 560,
        confirm: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, symbol: symbol, confirmation: confirmation, isReady: isReady, isDangerous: isDangerous, width: width, confirm: confirm, content: content
        ) { EmptyView() }
    }

    /// Something to read, then to close.
    init(title: String, symbol: String, width: Double = 560, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, confirmation: nil, width: width, confirm: {}, content: content) { EmptyView() }
    }
}

/// Return runs a button as it was when the sheet opened. What to do is kept here, always as it is now.
private final class LatestConfirmation {
    var confirm: () -> Void = {}
}

/// A question in a form: its name above, what answers it below.
struct Field<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.label)
                .foregroundStyle(Theme.secondary)
            control
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension EnvironmentValues {
    /// Brings a part of the sheet in view. `nil` outside a sheet.
    @Entry var sheetScroll: ScrollViewProxy?
}

/// What a sheet opens on: what was read, or what was typed and not taken.
struct Edited<Value>: Identifiable {
    let id = UUID()
    let value: Value

    init(_ value: Value) { self.value = value }
}

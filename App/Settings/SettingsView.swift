import SwiftUI
import UserNotifications

/// ⌘, : what is about the app rather than about a server.
struct SettingsView: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @State private var isSilenced = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.block) {
            Block(title: "Apparence") {
                HStack(spacing: 10) {
                    ForEach(Appearance.allCases, id: \.self) { choice in
                        ChoiceCard(title: choice.title, isSelected: appearance == choice) { appearance = choice } picture: { AppearancePicture(appearance: choice) }
                    }
                }
            }
            Block(title: "Prévenir quand l’app n’est pas devant") {
                VStack(spacing: 2) {
                    if isSilenced {
                        ListRow(symbol: "bell.slash", tint: Theme.warning, title: "macOS n’affiche pas les notifications de Trame", detail: "Réglages Système, Notifications") {
                            Button("Ouvrir") { if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { openURL(url) } }.buttonStyle(.secondary)
                        }
                    }
                    ForEach(News.Kind.allCases, id: \.self) { NewsSwitch(kind: $0) }
                }
            }
        }
        .padding(Spacing.page)
        .frame(width: 560)
        .background(Theme.page)
        .onChange(of: appearance) { appearance.apply() }
        .task { isSilenced = await NewsDesk.center?.notificationSettings().authorizationStatus == .denied }
    }
}

private struct NewsSwitch: View {
    let kind: News.Kind
    @AppStorage private var isOn: Bool

    init(kind: News.Kind) {
        self.kind = kind
        _isOn = AppStorage(wrappedValue: true, NewsDesk.key(of: kind))
    }

    var body: some View {
        AnswerRow(title: kind.title, symbol: kind.symbol) { Switch(title: kind.title, isOn: $isOn) }
    }
}

extension News.Kind {
    fileprivate var title: String {
        switch self {
        case .done: "Une tâche longue est terminée"
        case .failure: "Une tâche a échoué"
        case .outage: "Une machine ou un serveur s’arrête"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .done: "checkmark"
        case .failure: "exclamationmark.triangle"
        case .outage: "bolt.slash"
        }
    }
}

/// A window of the app in each of them.
private struct AppearancePicture: View {
    let appearance: Appearance

    var body: some View {
        HStack(spacing: 0) {
            switch appearance {
            case .system:
                window(.dark).frame(width: 46).clipped()
                window(.light).frame(width: 46, alignment: .trailing).clipped()
            case .dark: window(.dark)
            case .light: window(.light)
            }
        }
        .clipShape(.rect(cornerRadius: 6))
    }

    private func window(_ scheme: ColorScheme) -> some View {
        HStack(spacing: 0) {
            Theme.window.frame(width: 26)
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(Theme.accent).frame(width: 22, height: 5)
                RoundedRectangle(cornerRadius: 3).fill(Theme.block).frame(width: 54, height: 14)
                RoundedRectangle(cornerRadius: 3).fill(Theme.block).frame(width: 54, height: 14)
            }
            .frame(width: 66, height: 58)
            .background(Theme.page)
        }
        .frame(width: 92, height: 58)
        .environment(\.colorScheme, scheme)
    }
}

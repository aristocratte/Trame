import AppKit

/// Dark, light, or whatever the Mac is.
nonisolated enum Appearance: String, CaseIterable, Sendable {
    case system, dark, light

    static let key = "appearance"

    var title: String {
        switch self {
        case .system: "Auto"
        case .dark: "Sombre"
        case .light: "Clair"
        }
    }

    /// The one that was chosen last.
    static var chosen: Appearance { UserDefaults.standard.string(forKey: key).flatMap(Appearance.init) ?? .system }

    /// For every window, those of the system included.
    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .dark: NSAppearance(named: .darkAqua)
        case .light: NSAppearance(named: .aqua)
        }
    }
}

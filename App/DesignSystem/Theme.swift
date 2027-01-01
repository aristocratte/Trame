import AppKit
import SwiftUI

/// Surfaces, text and the few colours that mean something. Depth comes from the steps between surfaces, never from lines or shadows.
nonisolated enum Theme {
    /// Behind everything: the sidebar sits on it.
    static let window = Color(light: 0xE9E9EC, dark: 0x0A0A0B)
    /// In the sidebar: the ground of the machine that is open.
    static let sidebarGroup = Color(light: 0xDFDFE3, dark: 0x18181A)
    /// In the sidebar: the row of what is on show, and the one under the pointer.
    static let sidebarRow = Color(light: 0xFFFFFF, dark: 0x2B2B2E)
    static let sidebarRowHover = Color(light: 0xF2F2F4, dark: 0x19191B)
    /// The page, detached from the edges of the window.
    static let page = Color(light: 0xF6F6F7, dark: 0x131314)
    /// The frame of a tile, or a hollow in a page.
    static let well = Color(light: 0xEBEBEE, dark: 0x19191B)
    /// What the page is made of.
    static let block = Color(light: 0xFFFFFF, dark: 0x202023)
    /// Something to press or to fill, on a block.
    static let control = Color(light: 0xEFEFF1, dark: 0x2B2B2E)
    static let controlHover = Color(light: 0xE4E4E8, dark: 0x37373B)
    /// The part that slides under a choice.
    static let thumb = Color(light: 0xFFFFFF, dark: 0x434348)
    /// What a gauge has left.
    static let track = Color(light: 0xDCDCE1, dark: 0x3A3A3F)

    static let ink = Color(light: 0x1A1A1C, dark: 0xF2F2F3)
    static let secondary = Color(light: 0x5C5D63, dark: 0xA3A3A9)
    /// Never for something that has to be read.
    static let muted = Color(light: 0x85868C, dark: 0x77777E)

    /// Proxmox's orange: what is chosen, switched on, or the one thing to press.
    /// The same as `AccentColor` in the assets, for what the system draws by itself: carets, menus, alerts.
    static let accent = Color(light: 0xD9500F, dark: 0xF2682A)
    static let accentHover = Color(light: 0xC2470D, dark: 0xFF7C40)
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x1D0A02)

    static let good = Color(light: 0x15803D, dark: 0x46B97C)
    static let warning = Color(light: 0x915F0C, dark: 0xE5B344)
    static let danger = Color(light: 0xC2362B, dark: 0xEE6A5F)
    static let onDanger = Color(light: 0xFFFFFF, dark: 0x210604)
}

/// The colour a measure keeps wherever it is shown.
nonisolated enum Metric: String, CaseIterable, Identifiable {
    case processor, memory, network, disk

    var id: Self { self }

    var color: Color {
        switch self {
        case .processor: Theme.accent
        case .memory: Color(light: 0x2F6BEB, dark: 0x4C8DFF)
        case .network: Color(light: 0x0F8A76, dark: 0x1FAF94)
        case .disk: Color(light: 0xC23A7E, dark: 0xDD5A9B)
        }
    }

    /// The other direction of the same measure.
    var companion: Color {
        switch self {
        case .processor, .memory: Theme.muted
        case .network: Color(light: 0x7CCDBF, dark: 0x8ADCCB)
        case .disk: Color(light: 0xE9A3C5, dark: 0xF3B3D1)
        }
    }

    var title: String {
        switch self {
        case .processor: "Processeur"
        case .memory: "Mémoire"
        case .network: "Réseau"
        case .disk: "Disque"
        }
    }

    var symbol: String {
        switch self {
        case .processor: "cpu"
        case .memory: "memorychip"
        case .network: "network"
        case .disk: "internaldrive"
        }
    }
}

nonisolated enum Spacing {
    /// Between the edge of a page and what it holds.
    static let page = 24.0
    /// Between two blocks.
    static let block = 12.0
    /// Between the edge of a block and what it holds.
    static let inset = 18.0
}

nonisolated enum Radius {
    static let block = 16.0
    static let tile = 12.0
    static let control = 8.0
}

nonisolated extension Font {
    static let pageTitle = Font.system(size: 20, weight: .semibold)
    static let blockTitle = Font.system(size: 14, weight: .semibold)
    static let figure = Font.system(size: 23, weight: .semibold)
    static let label = Font.system(size: 13, weight: .medium)
    static let text = Font.system(size: 13)
    static let small = Font.system(size: 12)
    /// Logs and configuration files. Nothing else.
    static let code = Font.system(size: 12, design: .monospaced)
}

nonisolated enum Motion {
    static let hover = Animation.smooth(duration: 0.14)
    /// A choice that slides, a switch, a value that changes.
    static let state = Animation.smooth(duration: 0.24)
    /// Something that opens or makes room.
    static let layout = Animation.smooth(duration: 0.34)
}

nonisolated extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1
            )
        })
    }
}

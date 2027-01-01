import SwiftUI
import TerminalKit

/// The colours and the type of a terminal: dark in both themes, in the hues of the app.
nonisolated enum TerminalLook {
    static let background: UInt32 = 0x1A1A1C
    static let text: UInt32 = 0xE4E4E7
    /// Sixteen colours, dark then bright, in the order programs count them.
    static let palette: [UInt32] = [
        0x3F3F46, 0xEE6A5F, 0x46B97C, 0xE5B344, 0x5C9BFF, 0xE0689F, 0x35B5C4, 0xC6C6CC,
        0x8C8C94, 0xFF9489, 0x75DBA4, 0xF8D276, 0x94BEFF, 0xF79DC4, 0x7ADBE6, 0xFAFAFA,
    ]
    static let cursor: UInt32 = 0xF2682A
    /// Orange, dark enough for every colour to be read on it.
    static let selection: UInt32 = 0x5A2F1B

    static let sizes = 9.0...24
    static let usualSize = 13.0

    @MainActor static func style(size: Double) -> TerminalStyle {
        TerminalStyle(
            background: color(background), text: color(text), cursor: color(cursor), selection: color(selection), palette: palette.map(color), fontSize: size,
            margin: 12
        )
    }

    static func color(_ value: UInt32) -> Color { Color(light: value, dark: value) }
}

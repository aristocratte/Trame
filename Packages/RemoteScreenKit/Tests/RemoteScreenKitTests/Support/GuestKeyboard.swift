@testable import RemoteScreenKit

/// A machine that has a keyboard of its own, and types with it what it is told: what a person would read over there.
struct GuestKeyboard: Equatable {
    /// What each place types: alone, with shift, with AltGr. Written from the keyboards themselves, not from macOS.
    private let keys: [ScanCode: [Character]]
    private(set) var down: Set<ScanCode> = []
    private(set) var text = ""
    private(set) var isLit = false
    /// What was pressed with Ctrl, Alt or the Windows key: `⌃C`, `⌥⇥`.
    private(set) var shortcuts: [String] = []
    /// Alt or the Windows key pressed alone opens a menu.
    private(set) var menus = 0
    private var lastDown: ScanCode?

    static let french = GuestKeyboard(rows: [
        (0x29, "²&é\"'(-è_çà)=", " 1234567890°+", "  ~#{[|`\\^@]}"), (0x10, "azertyuiop^$", "AZERTYUIOP¨£", "  €        ¤"),
        (0x1E, "qsdfghjklmù", "QSDFGHJKLM%", ""), (0x2B, "*", "µ", ""), (0x56, "<", ">", ""), (0x2C, "wxcvbn,;:!", "WXCVBN?./§", ""),
    ])
    static let american = GuestKeyboard(rows: [
        (0x29, "`1234567890-=", "~!@#$%^&*()_+", ""), (0x10, "qwertyuiop[]", "QWERTYUIOP{}", ""),
        (0x1E, "asdfghjkl;'", "ASDFGHJKL:\"", ""), (0x2B, "\\", "|", ""), (0x2C, "zxcvbnm,./", "ZXCVBNM<>?", ""),
    ])

    private init(rows: [(first: UInt8, alone: String, shift: String, altGr: String)]) {
        var keys: [ScanCode: [Character]] = [:]
        for row in rows {
            let (alone, shift, altGr) = (Array(row.alone), Array(row.shift), Array(row.altGr))
            for index in alone.indices {
                // The key before 1 is numbered after the ones of its row.
                let place = row.first == 0x29 ? (index == 0 ? 0x29 : UInt8(index + 1)) : row.first + UInt8(index)
                keys[ScanCode(rawValue: place)] = [alone[index], shift[index], index < altGr.count ? altGr[index] : " "]
            }
        }
        self.keys = keys
    }

    mutating func feel(_ strokes: [RemoteStroke]) {
        for stroke in strokes {
            guard let place = stroke.place else { continue }
            guard stroke.isDown else {
                if lastDown == place, [.alt, .super, .rightSuper].contains(place) { menus += 1 }
                down.remove(place)
                continue
            }
            down.insert(place)
            lastDown = place
            if place == .capsLock { isLit.toggle() }
            let names: [ScanCode: Character] = [.space: " ", .return: "\n", .tab: "\t"]
            guard let letters = keys[place] ?? names[place].map({ [$0, $0, $0] }) else { continue }
            let held = [(ScanCode.control, "⌃"), (.rightControl, "⌃"), (.alt, "⌥"), (.super, "⌘"), (.rightSuper, "⌘")].filter { down.contains($0.0) }.map(\.1).joined()
            let isShifted = down.contains(.shift) || down.contains(.rightShift)
            if held.isEmpty {
                let letter = letters[down.contains(.altGr) ? 2 : isShifted ? 1 : 0]
                text += isLit && letter.isLetter ? (isShifted ? letter.lowercased() : letter.uppercased()) : String(letter)
            } else {
                shortcuts.append(held + (isShifted ? "⇧" : "") + String(letters[0]))
            }
        }
    }

    mutating func forget() { (text, shortcuts, menus) = ("", [], 0) }
}

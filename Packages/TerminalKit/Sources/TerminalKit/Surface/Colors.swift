import SwiftUI

/// The colours of the app, as numbers: the 256 of the programs, and those of the terminal itself.
struct Colors: Equatable {
    var text: RGB
    var background: RGB
    var cursor: RGB
    var selection: RGB
    var palette: [RGB]
}

extension Colors {
    init(_ style: TerminalStyle, in environment: EnvironmentValues) {
        func rgb(_ color: Color) -> RGB { RGB(color.resolve(in: environment)) }
        self.init(
            text: rgb(style.text), background: rgb(style.background), cursor: rgb(style.cursor), selection: rgb(style.selection),
            palette: Self.palette(startingWith: style.palette.map(rgb))
        )
    }

    /// Sixteen colours that the app chooses, then a cube and a scale of greys that are the same everywhere.
    static func palette(startingWith chosen: [RGB]) -> [RGB] {
        let missing = usual.dropFirst(chosen.count)
        let steps: [UInt8] = [0, 95, 135, 175, 215, 255]
        let cube = steps.flatMap { red in steps.flatMap { green in steps.map { RGB(red: red, green: green, blue: $0) } } }
        let greys = (0..<24).map { UInt8(8 + 10 * $0) }.map { RGB(red: $0, green: $0, blue: $0) }
        return chosen.prefix(16) + missing + cube + greys
    }

    /// Those of xterm, for a style that has fewer than sixteen.
    private static let usual: [RGB] = [
        0x000000, 0xCD0000, 0x00CD00, 0xCDCD00, 0x0000EE, 0xCD00CD, 0x00CDCD, 0xE5E5E5, 0x7F7F7F, 0xFF0000, 0x00FF00, 0xFFFF00, 0x5C5CFF, 0xFF00FF, 0x00FFFF, 0xFFFFFF,
    ].map { RGB(red: UInt8($0 >> 16 & 0xFF), green: UInt8($0 >> 8 & 0xFF), blue: UInt8($0 & 0xFF)) }
}

extension RGB {
    init(_ color: Color.Resolved) {
        func byte(_ part: Float) -> UInt8 { UInt8((min(max(part, 0), 1) * 255).rounded()) }
        self.init(red: byte(color.red), green: byte(color.green), blue: byte(color.blue))
    }

    /// Part of the way to another colour.
    func mixed(with other: RGB, _ share: Double) -> RGB {
        func mix(_ one: UInt8, _ other: UInt8) -> UInt8 { UInt8((Double(one) * (1 - share) + Double(other) * share).rounded()) }
        return RGB(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }
}

/// The two colours of a letter, once its pen, the marks of the person and the cursor have had their say.
struct Look: Equatable {
    var ink: RGB
    var ground: RGB
}

extension Colors {
    /// - Parameter isReversed: the program turned the whole screen over, black on white for white on black.
    func look(of pen: Pen, isReversed: Bool = false) -> Look {
        let (text, background) = isReversed ? (self.background, self.text) : (self.text, self.background)
        var look = Look(ink: color(pen.ink, isBold: pen.traits.contains(.bold)) ?? text, ground: color(pen.ground) ?? background)
        if pen.traits.contains(.inverse) { swap(&look.ink, &look.ground) }
        if pen.traits.contains(.dim) { look.ink = look.ink.mixed(with: look.ground, 0.45) }
        return look
    }

    /// A letter chosen for its own ground might not be seen on this one: it takes the colour of the text.
    func markedLook(of pen: Pen) -> Look {
        let stands = pen.ground == .standard && !pen.traits.contains(.inverse)
        return Look(ink: stands ? look(of: pen).ink : text, ground: selection)
    }

    var cursorLook: Look { Look(ink: background, ground: cursor) }

    /// Bold makes the first eight colours bright, as xterm does: `ls` counts on it to show folders in a blue that can be read.
    private func color(_ ink: Ink, isBold: Bool = false) -> RGB? {
        switch ink {
        case .standard: nil
        case .palette(let number): palette[Int(number) + (isBold && number < 8 ? 8 : 0)]
        case .exact(let color): color
        }
    }
}

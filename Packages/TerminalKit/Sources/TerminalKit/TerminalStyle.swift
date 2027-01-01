import SwiftUI

/// The colours and the type of the app. Sixteen colours, dark then bright.
public struct TerminalStyle: Equatable {
    public var background: Color
    public var text: Color
    public var cursor: Color
    public var selection: Color
    public var palette: [Color]
    public var fontSize: Double
    /// Around the text. Unlike a padding, it can be scrolled through and clicked, and the scroll bar stands in it.
    public var margin: Double

    public init(
        background: Color, text: Color, cursor: Color, selection: Color, palette: [Color], fontSize: Double = 13, margin: Double = 0
    ) {
        (self.background, self.text, self.cursor, self.selection, self.palette) = (background, text, cursor, selection, palette)
        (self.fontSize, self.margin) = (fontSize, margin)
    }
}

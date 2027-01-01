/// A place of the grid. Sixteen bytes and nothing to count references to: a history holds a million of them.
struct Cell: Equatable {
    enum Content: Equatable {
        /// Erased, or never written to. A space that was typed is a letter.
        case blank
        case letter(Unicode.Scalar)
        /// A letter with its accents, or an emoji made of several scalars. The line keeps them.
        case cluster(UInt16)
        /// The right half of the wide letter just before.
        case rest
    }

    var content: Content
    var pen: Pen

    init(_ content: Content, _ pen: Pen) { (self.content, self.pen) = (content, pen) }

    /// What erasing leaves: the ground, and nothing else.
    init(blankOn ground: Ink = .standard) { self.init(.blank, Pen(ground: ground)) }

    /// Shows nothing at all, not even a coloured ground.
    var isBare: Bool {
        if case .blank = content, case .standard = pen.ground { true } else { false }
    }
}

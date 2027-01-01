import AppKit

@MainActor extension Fit {
    /// The pointer of the machine, as large as the picture makes it.
    func cursor(_ shape: PointerShape) -> NSCursor {
        let points = frame.width / picture.width
        let size = NSSize(width: CGFloat(shape.image.width) * points, height: CGFloat(shape.image.height) * points)
        return NSCursor(image: NSImage(cgImage: shape.image, size: size), hotSpot: NSPoint(x: (CGFloat(shape.tipX) + 0.5) * points, y: (CGFloat(shape.tipY) + 0.5) * points))
    }
}

@MainActor extension NSCursor {
    /// For a machine that draws its pointer in the picture, a little late, or not at all: the hand is never lost, and there are never two arrows.
    static let dot = NSCursor(image: NSImage(size: NSSize(width: 7, height: 7), flipped: false) { area in
        NSColor.black.setFill()
        NSBezierPath(ovalIn: area.insetBy(dx: 0.5, dy: 0.5)).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: area.insetBy(dx: 1.5, dy: 1.5)).fill()
        return true
    }, hotSpot: NSPoint(x: 3.5, y: 3.5))
}

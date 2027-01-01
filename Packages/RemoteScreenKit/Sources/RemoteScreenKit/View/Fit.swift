import CoreGraphics

/// How the picture sits in the view: whole, in the middle, as large as it can be.
struct Fit: Equatable {
    /// In points of the view, on whole pixels of the display.
    let frame: CGRect
    /// How many pixels of the display one of the machine takes.
    let scale: CGFloat
    /// In pixels of the machine.
    let picture: CGSize

    /// `nil` when there is nothing to show, or no room for it.
    init?(picture: CGSize, in view: CGSize, pixelsPerPoint: CGFloat) {
        let room = CGSize(width: view.width * pixelsPerPoint, height: view.height * pixelsPerPoint)
        guard picture.width >= 1, picture.height >= 1, room.width >= 1, room.height >= 1 else { return nil }
        let largest = min(room.width / picture.width, room.height / picture.height)
        // A little smaller, text is sharp instead of blurred: nobody misses the few pixels around it.
        scale = largest >= 1 && largest / largest.rounded(.down) < 1.04 ? largest.rounded(.down) : largest
        let size = CGSize(width: max(1, (picture.width * scale).rounded()), height: max(1, (picture.height * scale).rounded()))
        frame = CGRect(
            x: ((room.width - size.width) / 2).rounded(.down) / pixelsPerPoint, y: ((room.height - size.height) / 2).rounded(.down) / pixelsPerPoint,
            width: size.width / pixelsPerPoint, height: size.height / pixelsPerPoint
        )
        self.picture = picture
    }

    /// Each pixel of the machine is a square of the display.
    var isWhole: Bool { scale == scale.rounded() }

    /// The pixel under a point of the view, or the nearest one when the hand has gone past the edge.
    func pixel(at point: CGPoint) -> (x: Int, y: Int) {
        func place(_ distance: CGFloat, of length: CGFloat, over count: CGFloat) -> Int {
            Int(min(max(distance / length * count, 0), count - 1))
        }
        return (
            place(point.x - frame.minX, of: frame.width, over: picture.width),
            place(point.y - frame.minY, of: frame.height, over: picture.height)
        )
    }
}

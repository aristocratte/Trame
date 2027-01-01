import SwiftUI

/// Where a picture larger than its frame has to be for the pointer to reach all of it: at one end when the pointer is there.
///
/// The wheel belongs to the machine, so there is nothing else to pull it with.
nonisolated enum RealSize {
    /// Close to an edge counts as on it.
    private static let margin = 36.0

    /// Of the top left corner of the picture. One that fits stays in the middle.
    static func origin(of picture: CGSize, in frame: CGSize, pointer: CGPoint) -> CGPoint {
        CGPoint(x: origin(picture.width, frame.width, pointer.x), y: origin(picture.height, frame.height, pointer.y))
    }

    private static func origin(_ length: Double, _ room: Double, _ pointer: Double) -> Double {
        guard length > room else { return ((room - length) / 2).rounded() }
        let share = min(max((pointer - margin) / max(1, room - 2 * margin), 0), 1)
        return ((room - length) * share).rounded()
    }
}

/// Shows something at its own size, and slides it under the pointer when it is larger than the frame.
///
/// The same view as the one that fills the frame: it would lose the keyboard if it were made again.
struct RealSizeFrame<Content: View>: View {
    /// `nil`: that of the frame.
    let size: CGSize?
    @ViewBuilder let content: Content
    /// `nil` until it has come by.
    @State private var pointer: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            let (frame, size) = (geometry.size, size ?? geometry.size)
            let origin = RealSize.origin(of: size, in: frame, pointer: pointer ?? CGPoint(x: frame.width / 2, y: frame.height / 2))
            content
                .frame(width: size.width, height: size.height)
                .offset(x: origin.x, y: origin.y)
        }
        .clipped()
        .onContinuousHover { phase in if case .active(let place) = phase { pointer = place } }
    }
}

import CoreGraphics
import Synchronization

/// What the conversation has to show. The main thread takes the last of it when it is free: what came in between is forgotten, and nothing piles up.
final class Stage: Sendable {
    struct Scene: Sendable, Equatable {
        /// `nil` until the machine lets this side in. Changes together with the picture.
        var size: CGSize?
        var picture: Picture?
        /// `nil` when the machine draws it in its picture, or hides it.
        var pointer: PointerShape?
        var wantsMoves = false
        var takesScanCodes = false
        /// `nil` until the machine says.
        var locks: Locks?
    }

    private let scene = Mutex(Scene())
    private let taken = Mutex<Picture?>(nil)
    let (changes, change) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

    /// The picture on the screen, that must not be drawn again. The window server only says so itself a little later.
    var shown: Picture? { taken.withLock { $0 } }

    func take() -> Scene {
        scene.withLock { scene in
            taken.withLock { $0 = scene.picture }
            return scene
        }
    }

    func set(_ edit: (inout Scene) -> Void) {
        scene.withLock { scene in edit(&scene) }
        change.yield()
    }
}

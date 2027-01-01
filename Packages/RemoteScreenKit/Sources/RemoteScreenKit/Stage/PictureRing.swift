import Accelerate
import IOSurface

/// The pictures that take turns on the screen, so that none is ever drawn while it is being shown.
///
/// Each one remembers what it has missed since its last turn: only that is copied into it.
struct PictureRing {
    private struct Turn {
        let picture: Picture
        var missed: Tiles
    }

    /// The latest one given out comes last.
    private var turns: [Turn] = []

    /// A picture that shows what the canvas holds now, other than the one on the screen.
    mutating func picture(of canvas: Canvas, besides shown: Picture?) throws -> Picture {
        let touched = canvas.takeTouched()
        for index in turns.indices { turns[index].missed.formUnion(touched) }

        var turn = try free(for: canvas, besides: shown)
        canvas.draw(turn.missed.areas, on: turn.picture.surface)
        turn.missed.removeAll()
        turns.append(turn)
        return turn.picture
    }

    /// Takes one that nobody looks at. Three are enough unless the window server is late, and the oldest does then.
    private mutating func free(for canvas: Canvas, besides shown: Picture?) throws -> Turn {
        let resting = turns.indices.dropLast().filter { turns[$0].picture != shown }
        if let index = resting.first(where: { !turns[$0].picture.surface.isInUse }) ?? (turns.count == 4 ? resting.first : nil) { return turns.remove(at: index) }
        var everything = Tiles(width: canvas.width, height: canvas.height)
        everything.insert(canvas.everything)
        return Turn(picture: try Picture(width: canvas.width, height: canvas.height), missed: everything)
    }
}

extension Canvas {
    /// The byte that means nothing here is what makes a pixel opaque there.
    fileprivate func draw(_ areas: [Area], on surface: IOSurface) {
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        for area in areas {
            var source = vImage_Buffer(data: row(area.y, from: area.x), height: vImagePixelCount(area.height), width: vImagePixelCount(area.width), rowBytes: bytesPerRow)
            var target = source
            target.data = surface.baseAddress + (area.y * surface.bytesPerRow + area.x * 4)
            target.rowBytes = surface.bytesPerRow
            vImagePermuteChannelsWithMaskedInsert_ARGB8888(&source, &target, [0, 1, 2, 3], 0b0001, [0, 0, 0, 255], vImage_Flags(kvImageDoNotTile))
        }
    }
}

import CoreGraphics
import CoreVideo
import IOSurface

/// A finished picture, in memory the graphics card reads by itself: showing it copies nothing.
struct Picture: Sendable, Equatable {
    let surface: IOSurface

    var size: CGSize { CGSize(width: surface.width, height: surface.height) }

    init(width: Int, height: Int) throws {
        guard let surface = IOSurface(properties: [
            .width: width, .height: height, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA,
        ]) else { throw Fault.noMemory }
        self.surface = surface
        // Without it, a display that shows more colours than the machine knows makes them all too bright.
        if let colours = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() { IOSurfaceSetValue(surface as IOSurfaceRef, kIOSurfaceColorSpace, colours) }
    }

    static func == (one: Picture, other: Picture) -> Bool { one.surface === other.surface }
}

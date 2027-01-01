import CoreGraphics
import Foundation
import ImageIO

/// Draws a JPEG that fills `area` exactly. What says it is something else is not even opened.
func drawPhoto(_ bytes: UnsafeRawBufferPointer, in area: Area, on canvas: Canvas) throws {
    let options = [kCGImageSourceTypeIdentifierHint: "public.jpeg", kCGImageSourceShouldCache: false] as CFDictionary
    guard bytes.starts(with: [0xFF, 0xD8, 0xFF]), let source = CGImageSourceCreateWithData(Data(bytes) as CFData, options), CGImageSourceGetType(source) as String? == "public.jpeg",
          // Before anything is decoded: a small file can say that it is an immense picture.
          let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
          facts[kCGImagePropertyPixelWidth] as? Int == area.width, facts[kCGImagePropertyPixelHeight] as? Int == area.height,
          let photo = CGImageSourceCreateImageAtIndex(source, 0, options), let colours = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: canvas.row(area.y, from: area.x), width: area.width, height: area.height, bitsPerComponent: 8, bytesPerRow: canvas.bytesPerRow, space: colours,
              bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
          ) else { throw Fault.nonsense("une photo abîmée") }
    context.interpolationQuality = .none
    // The colours are those of the rest of the screen, whatever the photo says of them.
    context.draw(photo.copy(colorSpace: colours) ?? photo, in: CGRect(x: 0, y: 0, width: area.width, height: area.height))
}

// Draws the logo and all that is made from it: swift Tools/Icon/icon.swift
// Two bands of threads that cross, as in the weave a « trame » is: the weft stops where the warp passes over it, and that writes a T.
import AppKit

/// Threads as thick as the strokes of a gauge, in a square of `side`.
struct Mark {
    var side: Double
    /// In each band.
    var threads = 3
    var thickness: Double
    var gap: Double
    /// What is seen of the weft on each side.
    var arm: Double
    var height: Double
    /// A T weighs more at the top: it sits a little under the middle.
    var drop = 0.0
    var radius: Double

    static let full = Mark(side: 1024, thickness: 58, gap: 30, arm: 176, height: 616, drop: 10, radius: 22)

    /// On whole pixels, and with fewer threads, where there is no room for the others.
    static let small = [
        Mark(side: 16, threads: 2, thickness: 2, gap: 1, arm: 3, height: 12, radius: 0.5),
        Mark(side: 20, threads: 2, thickness: 2, gap: 1, arm: 4, height: 14, radius: 0.5),
        Mark(side: 24, thickness: 2, gap: 1, arm: 4, height: 18, radius: 0.6),
        Mark(side: 32, thickness: 2, gap: 1, arm: 6, height: 22, radius: 0.7),
    ]

    static func at(_ side: Double) -> Mark { small.first { $0.side == side } ?? full }

    var bars: [CGRect] {
        let band = Double(threads) * thickness + Double(threads - 1) * gap, width = band + 2 * (arm + gap)
        let left = ((side - width) / 2).rounded(.down), top = ((side - height) / 2).rounded(.down) + drop
        return (0..<threads).flatMap { rank in
            let step = Double(rank) * (thickness + gap)
            return [
                CGRect(x: left, y: top + step, width: arm, height: thickness),
                CGRect(x: left + width - arm, y: top + step, width: arm, height: thickness),
                CGRect(x: left + arm + gap + step, y: top, width: thickness, height: height),
            ]
        }
    }
}

struct Paint {
    let hex: UInt32
    var web: String { String(format: "#%06X", hex) }
    var parts: [Double] { [16, 8, 0].map { Double(hex >> $0 & 0xFF) / 255 } }
    var icon: String { "srgb:" + (parts + [1]).map { String(format: "%.5f", $0) }.joined(separator: ",") }
    var cgColor: CGColor { CGColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1) }

    // Those of `Theme`.
    static let accent = Paint(hex: 0xF2682A), onAccent = Paint(hex: 0x1D0A02), dark = Paint(hex: 0x18181A), ink = Paint(hex: 0x1A1A1C), light = Paint(hex: 0xF2F2F3), white = Paint(hex: 0xFFFFFF)
}

func number(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value) }

func svg(_ box: CGRect, _ shapes: [String]) -> String {
    let frame = [box.minX, box.minY, box.width, box.height].map(number)
    return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(frame[2])\" height=\"\(frame[3])\" viewBox=\"\(frame.joined(separator: " "))\">\(shapes.joined())</svg>\n"
}

func bars(_ mark: Mark, _ paint: Paint) -> String {
    "<g fill=\"\(paint.web)\">" + mark.bars.map { "<rect x=\"\(number($0.minX))\" y=\"\(number($0.minY))\" width=\"\(number($0.width))\" height=\"\(number($0.height))\" rx=\"\(number(mark.radius))\"/>" }.joined() + "</g>"
}

func write(_ text: String, _ path: String) throws { try write(Data(text.utf8), path) }

func write(_ data: Data, _ path: String) throws {
    let file = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file)
}

func write(_ object: Any, _ path: String) throws {
    try write(JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), path)
}

// The icon of the Mac. The system cuts its shape, and asks for other colours in the dark and when it is tinted.
let solid = { (paint: Paint) in ["solid": paint.icon] }
try write(svg(CGRect(x: 0, y: 0, width: 1024, height: 1024), [bars(.full, .onAccent)]), "Resources/AppIcon.icon/Assets/mark.svg")
try write([
    "fill-specializations": [["value": solid(.accent)], ["appearance": "dark", "value": solid(.dark)]],
    "groups": [[
        "layers": [[
            "name": "mark", "image-name": "mark.svg", "glass": false,
            "fill-specializations": [["value": solid(.onAccent)], ["appearance": "dark", "value": solid(.accent)], ["appearance": "tinted", "value": solid(.white)]],
        ] as [String: Any]],
        "shadow": ["kind": "none", "opacity": 0], "specular": false, "translucency": ["enabled": false, "value": 0],
    ] as [String: Any]],
    "supported-platforms": ["squares": ["macOS"]],
], "Resources/AppIcon.icon/icon.json")

// The mark inside the app, which takes the colour of the text around it.
let frame = Mark.full.bars.dropFirst().reduce(Mark.full.bars[0]) { $0.union($1) }
try write(svg(frame, [bars(.full, .onAccent)]), "Resources/Assets.xcassets/Mark.imageset/mark.svg")
try write([
    "images": [["idiom": "universal", "filename": "mark.svg"]], "info": ["author": "xcode", "version": 1],
    "properties": ["preserves-vector-representation": true, "template-rendering-intent": "template"],
], "Resources/Assets.xcassets/Mark.imageset/Contents.json")

// Everywhere else: a page, a document, Windows, the web.
func picture(_ side: Int) -> Data {
    let mark = Mark.at(Double(side)), scale = Double(side) / mark.side
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: Double(side))
    context.scaleBy(x: scale, y: -scale)
    context.setFillColor(Paint.accent.cgColor)
    context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: mark.side, height: mark.side), cornerWidth: mark.side * 0.22, cornerHeight: mark.side * 0.22, transform: nil))
    context.fillPath()
    context.setFillColor(Paint.onAccent.cgColor)
    for bar in mark.bars { context.addPath(CGPath(roundedRect: bar, cornerWidth: mark.radius, cornerHeight: mark.radius, transform: nil)) }
    context.fillPath()
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

/// Windows keeps every size in one file, each as a picture of its own.
func windowsIcon(_ sides: [Int]) -> Data {
    func bytes(_ value: Int, _ count: Int) -> Data { Data((0..<count).map { UInt8(value >> (8 * $0) & 0xFF) }) }
    let pictures = sides.map(picture)
    var file = bytes(0, 2) + bytes(1, 2) + bytes(sides.count, 2), offset = 6 + 16 * sides.count
    for (side, data) in zip(sides, pictures) {
        file += bytes(side % 256, 1) + bytes(side % 256, 1) + bytes(0, 2) + bytes(1, 2) + bytes(32, 2) + bytes(data.count, 4) + bytes(offset, 4)
        offset += data.count
    }
    return pictures.reduce(file, +)
}

/// The name beside the mark, as shapes: no font to have.
func name(_ text: String, height: Double, x: Double, middle: Double, _ paint: Paint) -> (shape: String, end: Double) {
    guard let probe = NSFont(name: "InterDisplay-SemiBold", size: 1000) else { fatalError("Inter Display manque") }
    let font = CTFontCreateWithName("InterDisplay-SemiBold" as CFString, 1000 * height / probe.capHeight, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    var path = "", end = x
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        for index in 0..<CTRunGetGlyphCount(run) {
            var glyph = CGGlyph(), place = CGPoint(), advance = CGSize()
            CTRunGetGlyphs(run, CFRange(location: index, length: 1), &glyph)
            CTRunGetPositions(run, CFRange(location: index, length: 1), &place)
            CTRunGetAdvances(run, CFRange(location: index, length: 1), &advance)
            end = x + place.x + advance.width
            let at = { (point: CGPoint) in "\(number(x + place.x + point.x)) \(number(middle + height / 2 - point.y))" }
            CTFontCreatePathForGlyph(font, glyph, nil)?.applyWithBlock { step in
                let points = step.pointee.points
                switch step.pointee.type {
                case .moveToPoint: path += "M" + at(points[0])
                case .addLineToPoint: path += "L" + at(points[0])
                case .addQuadCurveToPoint: path += "Q" + at(points[0]) + " " + at(points[1])
                case .addCurveToPoint: path += "C" + at(points[0]) + " " + at(points[1]) + " " + at(points[2])
                case .closeSubpath: path += "Z"
                @unknown default: break
                }
            }
        }
    }
    return ("<path fill=\"\(paint.web)\" d=\"\(path)\"/>", end)
}

let tile = "<rect width=\"1024\" height=\"1024\" rx=\"225\" fill=\"\(Paint.accent.web)\"/>"
try write(svg(frame, [bars(.full, .accent)]), "design/logo/marque.svg")
try write(svg(CGRect(x: 0, y: 0, width: 1024, height: 1024), [tile, bars(.full, .onAccent)]), "design/logo/icone.svg")
for (file, paint) in [("logo-fond-sombre", Paint.light), ("logo-fond-clair", .ink)] {
    let word = name("Trame", height: 470, x: 1300, middle: 512, paint)
    try write(svg(CGRect(x: 0, y: 0, width: word.end.rounded(.up), height: 1024), [tile, bars(.full, .onAccent), word.shape]), "design/logo/\(file).svg")
}
try write(picture(1024), "design/logo/icone.png")
try write(windowsIcon([16, 20, 24, 32, 40, 48, 64, 128, 256]), "design/logo/icone.ico")

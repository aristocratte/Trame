import Accelerate

/// The picture of the machine as it is being put together, 32 bits a pixel: blue, green, red, and a byte that means nothing.
///
/// Its functions trust the area they are given: `check` is where a rectangle that came from the machine is judged.
final class Canvas {
    let width: Int
    let height: Int
    private let pixels: UnsafeMutablePointer<UInt32>
    /// What was drawn since the picture was last shown.
    private(set) var touched: Tiles

    /// Black, or what `old` was showing where both have a pixel.
    init(width: Int, height: Int, keeping old: Canvas? = nil) throws {
        guard (1...Limit.side).contains(width), (1...Limit.side).contains(height), width * height <= Limit.pixels else {
            throw Fault.nonsense("un écran de \(width) × \(height)")
        }
        (self.width, self.height) = (width, height)
        pixels = .allocate(capacity: width * height)
        pixels.initialize(repeating: 0, count: width * height)
        touched = Tiles(width: width, height: height)
        touched.insert(everything)
        guard let old else { return }
        for y in 0..<min(height, old.height) { row(y).update(from: old.row(y), count: min(width, old.width)) }
    }

    deinit { pixels.deallocate() }

    var everything: Area { Area(x: 0, y: 0, width: width, height: height) }
    var bytesPerRow: Int { width * 4 }

    /// A rectangle has to lie inside the picture.
    func check(_ area: Area) throws {
        guard area.x + area.width <= width, area.y + area.height <= height else { throw Fault.nonsense("un rectangle hors de l’image") }
    }

    /// Where a pixel is, the rest of its line after it.
    func row(_ y: Int, from x: Int = 0) -> UnsafeMutablePointer<UInt32> { pixels + (y * width + x) }

    func touch(_ area: Area) { touched.insert(area) }

    /// Gives what was drawn since the last time, and forgets it.
    func takeTouched() -> Tiles {
        defer { touched.removeAll() }
        return touched
    }

    func fill(_ area: Area, with colour: UInt32) {
        for y in area.y..<area.y + area.height { row(y, from: area.x).fill(area.width, with: colour) }
    }

    /// Pixels as they are, line after line, that need not all be there.
    func draw(from wire: Wire, in area: Area) async throws {
        guard !area.isEmpty else { return }
        for y in area.y..<area.y + area.height {
            try await wire.read(area.width * 4) { UnsafeMutableRawPointer(row(y, from: area.x)).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        }
    }

    /// Three bytes a pixel, line after line.
    func draw(_ bytes: UnsafePointer<UInt8>, _ order: ColourOrder, in area: Area) {
        guard !area.isEmpty else { return }
        var source = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: bytes), height: vImagePixelCount(area.height), width: vImagePixelCount(area.width), rowBytes: area.width * 3)
        var target = vImage_Buffer(data: row(area.y, from: area.x), height: source.height, width: source.width, rowBytes: bytesPerRow)
        // The names of vImage are for red first: the other order is the same work with other names.
        switch order {
        case .redFirst: vImageConvert_RGB888toBGRA8888(&source, nil, 0, &target, false, vImage_Flags(kvImageDoNotTile))
        case .blueFirst: vImageConvert_RGB888toRGBA8888(&source, nil, 0, &target, false, vImage_Flags(kvImageDoNotTile))
        }
    }

    /// Numbers of colours, side by side from the heaviest bit, each line on whole bytes. The palette has 256 colours, so that every number has one.
    ///
    /// By the libraries of the system, that are fast also when this code is not optimized.
    func draw(_ bytes: UnsafePointer<UInt8>, bitsPerPixel bits: Int, _ palette: [UInt32], in area: Area) {
        guard !area.isEmpty else { return }
        let (height, width, flags) = (vImagePixelCount(area.height), vImagePixelCount(area.width), vImage_Flags(kvImageDoNotTile))
        var packed = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: bytes), height: height, width: width, rowBytes: (area.width * bits + 7) / 8)
        var target = vImage_Buffer(data: row(area.y, from: area.x), height: height, width: width, rowBytes: bytesPerRow)
        withUnsafeTemporaryAllocation(byteCount: bits == 8 ? 0 : area.pixels, alignment: 64) { room in
            // One byte for each number.
            var numbers = bits == 8 ? packed : vImage_Buffer(data: room.baseAddress, height: height, width: width, rowBytes: area.width)
            let same = (0..<16).map { Pixel_8($0) }
            switch bits {
            case 1: vImageConvert_Indexed1toPlanar8(&packed, &numbers, same, flags)
            case 2: vImageConvert_Indexed2toPlanar8(&packed, &numbers, same, flags)
            case 4: vImageConvert_Indexed4toPlanar8(&packed, &numbers, same, flags)
            default: break
            }
            // It speaks of numbers with decimals, and only moves four bytes.
            palette.withUnsafeBytes { _ = vImageLookupTable_Planar8toPlanarF(&numbers, &target, $0.baseAddress!.assumingMemoryBound(to: Pixel_F.self), flags) }
        }
    }

    /// Moves a part of the picture to `area`, even onto itself.
    func copy(fromX x: Int, y: Int, to area: Area) {
        let lines = 0..<area.height
        // The lines that are about to be covered go first.
        for line in y < area.y ? Array(lines.reversed()) : Array(lines) {
            memmove(row(area.y + line, from: area.x), row(y + line, from: x), area.width * 4)
        }
    }
}

extension UnsafeMutablePointer<UInt32> {
    func fill(_ count: Int, with colour: UInt32) {
        guard count > 8 else {
            for index in 0..<count { self[index] = colour }
            return
        }
        withUnsafePointer(to: colour) { memset_pattern4(self, $0, count * 4) }
    }
}

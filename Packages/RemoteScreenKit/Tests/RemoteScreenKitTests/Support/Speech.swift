@testable import RemoteScreenKit

/// What a machine says, in bytes.
enum Speech {
    static let version = Array("RFB 003.008\n".utf8)

    static func size(width: Int, height: Int, name: String = "QEMU (essai)") -> [UInt8] {
        let format: [UInt8] = [32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0]
        return UInt16(width).wire + UInt16(height).wire + format + words(name)
    }

    static func words(_ text: String) -> [UInt8] { UInt32(text.utf8.count).wire + Array(text.utf8) }

    /// All that comes before the first picture, for a client whose answers nobody checks.
    static func opening(width: Int, height: Int) -> [UInt8] { version + [1, 1] + UInt32(0).wire + size(width: width, height: height) }

    static func update(_ rectangles: [UInt8]..., announcing count: Int? = nil) -> [UInt8] {
        [0, 0] + UInt16(count ?? rectangles.count).wire + rectangles.joined()
    }

    static func rectangle(_ area: Area, _ encoding: Int32, _ body: [UInt8] = []) -> [UInt8] {
        [area.x, area.y, area.width, area.height].flatMap { UInt16($0).wire } + UInt32(bitPattern: encoding).wire + body
    }

    static func rectangle(_ area: Area, _ encoding: Encoding, _ body: [UInt8] = []) -> [UInt8] { rectangle(area, encoding.rawValue, body) }
    static func rectangle(_ area: Area, _ news: News, _ body: [UInt8] = []) -> [UInt8] { rectangle(area, news.rawValue, body) }
}

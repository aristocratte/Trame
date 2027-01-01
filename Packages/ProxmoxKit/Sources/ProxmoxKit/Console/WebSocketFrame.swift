import Foundation

/// What a WebSocket is cut into (RFC 6455, section 5.2): a few bytes that say what follows and how long it is, then the payload.
enum WebSocketFrame {
    enum Kind: UInt8 {
        case continuation = 0x0
        case text = 0x1
        case binary = 0x2
        case close = 0x8
        case ping = 0x9
        case pong = 0xA

        /// Between the two ends of the socket, and nothing to do with what it carries.
        var isControl: Bool { rawValue >= Kind.close.rawValue }
    }

    /// The most a control frame can hold.
    static let controlLimit = 125

    /// A whole message, masked as a client has to.
    static func encode(_ kind: Kind, _ payload: Data = Data()) -> Data {
        var frame = Data([0x80 | kind.rawValue])
        switch payload.count {
        case ...controlLimit: frame.append(0x80 | UInt8(payload.count))
        case ...Int(UInt16.max):
            frame.append(0x80 | 126)
            withUnsafeBytes(of: UInt16(payload.count).bigEndian) { frame.append(contentsOf: $0) }
        default:
            frame.append(0x80 | 127)
            withUnsafeBytes(of: UInt64(payload.count).bigEndian) { frame.append(contentsOf: $0) }
        }
        let mask = (0..<4).map { _ in UInt8.random(in: .min ... .max) }
        frame.append(contentsOf: mask)
        frame.append(contentsOf: payload.enumerated().map { $0.element ^ mask[$0.offset & 3] })
        return frame
    }

    /// Bytes that belong together, in as many messages as it takes.
    ///
    /// Proxmox hangs up on a frame of more than 128 KiB, and on a message cut into several frames. It carries the bytes on without minding where a message ends.
    static func stream(_ bytes: Data) -> Data {
        var frames = Data()
        var rest = bytes
        while !rest.isEmpty {
            frames.append(encode(.binary, rest.prefix(65_536)))
            rest = rest.dropFirst(65_536)
        }
        return frames
    }
}

/// Takes apart what a server sends, wherever the network has cut it.
///
/// A payload is handed on as it comes. None is kept until it is complete, so a frame that lies about its length costs nothing.
struct WebSocketFrameReader {
    struct Portion: Equatable {
        var payload = Data()
        /// What the last ping held: the server expects it back.
        var ping: Data?
        /// Nothing after it is read.
        var ending: Ending?
    }

    enum Ending {
        case goodbye
        /// Not a WebSocket, or no longer.
        case nonsense
    }

    private struct Frame {
        let kind: WebSocketFrame.Kind
        var missing: UInt64
    }

    private var header: [UInt8] = []
    private var frame: Frame?
    /// The payload of a control frame, the only one that has to be complete.
    private var control = Data()

    mutating func read(_ bytes: Data) -> Portion {
        var portion = Portion()
        var rest = bytes
        while portion.ending == nil {
            guard var frame else {
                guard let byte = rest.popFirst() else { break }
                header.append(byte)
                guard header.count == Self.size(of: header) else { continue }
                frame = Self.frame(announcedBy: header)
                if frame == nil { portion.ending = .nonsense }
                header.removeAll(keepingCapacity: true)
                continue
            }
            let part = rest.prefix(Int(clamping: frame.missing))
            rest = rest.dropFirst(part.count)
            frame.missing -= UInt64(part.count)
            if frame.kind.isControl { control += part } else { portion.payload += part }

            self.frame = frame.missing > 0 ? frame : nil
            if frame.missing > 0 { break }
            switch frame.kind {
            case .ping: portion.ping = control
            case .close: portion.ending = .goodbye
            default: break
            }
            control = Data()
        }
        return portion
    }

    /// How long a header is, which its second byte tells.
    private static func size(of header: [UInt8]) -> Int {
        guard header.count >= 2 else { return 2 }
        return switch header[1] & 0x7F {
        case 126: 4
        case 127: 10
        default: 2
        }
    }

    private static func frame(announcedBy header: [UInt8]) -> Frame? {
        let length = header.count == 2 ? UInt64(header[1] & 0x7F) : header[2...].reduce(0) { $0 << 8 | UInt64($1) }
        // No extension was agreed on, and only a client masks.
        guard header[0] & 0x70 == 0, header[1] & 0x80 == 0, let kind = WebSocketFrame.Kind(rawValue: header[0] & 0x0F),
              !kind.isControl || length <= WebSocketFrame.controlLimit
        else { return nil }
        return Frame(kind: kind, missing: length)
    }
}

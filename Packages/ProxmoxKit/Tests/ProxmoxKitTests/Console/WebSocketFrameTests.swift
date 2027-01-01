import Foundation
import Testing
@testable import ProxmoxKit

struct WebSocketFrameTests {
    /// Three texts of the three sizes a length can have, a ping in the middle, and a goodbye.
    private static let conversation = Visitor.frame(Data("é".utf8), first: 0x81) + Visitor.frame(Data(repeating: 1, count: 300))
        + Visitor.frame(Data("are you there?".utf8), first: 0x89) + Visitor.frame(Data(), first: 0x82)
        + Visitor.frame(Data(repeating: 2, count: 70_000), first: 0x02) + Visitor.frame(Data("end".utf8), first: 0x80) + Visitor.frame(Data(), first: 0x88)
    private static let words = Data("é".utf8) + Data(repeating: 1, count: 300) + Data(repeating: 2, count: 70_000) + Data("end".utf8)

    @Test(arguments: [1, 2, 3, 7, 125, 4096, 1 << 20])
    func `frames are read the same wherever the network cuts them`(size: Int) {
        var reader = WebSocketFrameReader()
        var rest = Self.conversation, heard = Data(), pings: [Data] = [], endings = 0
        while !rest.isEmpty {
            let portion = reader.read(rest.prefix(size))
            rest = rest.dropFirst(size)
            heard += portion.payload
            pings += [portion.ping].compactMap { $0 }
            if portion.ending == .goodbye { endings += 1 }
        }
        #expect(heard == Self.words)
        #expect(pings == [Data("are you there?".utf8)])
        #expect(endings == 1)
    }

    @Test func `what comes before nonsense is not lost, what comes after is not read`() {
        var reader = WebSocketFrameReader()
        let portion = reader.read(Visitor.frame(Data("good".utf8)) + Data([0xF2, 3]) + Visitor.frame(Data("bad".utf8)))
        #expect(portion == .init(payload: Data("good".utf8), ending: .nonsense))
    }

    @Test(arguments: [0, 1, 125, 126, 65_535, 65_536, 200_000])
    func `a frame of ours is whole, masked, and says its length`(count: Int) throws {
        let payload = Data((0..<count).map { UInt8(truncatingIfNeeded: $0) })
        let frame = [UInt8](WebSocketFrame.encode(.binary, payload))
        #expect(frame[0] == 0x82)
        #expect(frame[1] & 0x80 != 0)
        let header = switch count {
        case ...125: 2
        case ...65_535: 4
        default: 10
        }
        let length = header == 2 ? Int(frame[1] & 0x7F) : frame[2..<header].reduce(0) { $0 << 8 | Int($1) }
        #expect(length == count)
        let mask = frame[header..<header + 4].map { $0 }
        #expect(Data(frame[(header + 4)...].enumerated().map { $0.element ^ mask[$0.offset & 3] }) == payload)
    }

    @Test func `nothing to say is not a frame`() {
        #expect(WebSocketFrame.stream(Data()).isEmpty)
    }
}

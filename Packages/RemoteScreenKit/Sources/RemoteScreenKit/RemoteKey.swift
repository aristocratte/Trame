/// A key as VNC names it, a keysym of X11.
public struct RemoteKey: Hashable, Sendable {
    public let keysym: UInt32

    public init(keysym: UInt32) { self.keysym = keysym }

    public static let control = RemoteKey(keysym: 0xFFE3)
    public static let alt = RemoteKey(keysym: 0xFFE9)
    public static let delete = RemoteKey(keysym: 0xFFFF)
    public static func function(_ number: Int) -> RemoteKey { RemoteKey(keysym: 0xFFBD + UInt32(number)) }
}

/// The keyboard a machine believes it has. It never says which one: only the person knows.
public enum RemoteKeyboard: Hashable, Sendable, CaseIterable {
    /// In the same language as this Mac's. What is printed on a key comes out, also where Apple and the PC have put it at different places.
    case likeThisMac
    /// What a machine has when nobody chose one.
    case american

    /// The layout macOS has for it, beside the one of this Mac.
    func layout(besides mac: String) -> String {
        switch self {
        case .american: "com.apple.keylayout.US"
        case .likeThisMac: Self.twins[mac] ?? mac
        }
    }

    /// The PC keyboards that macOS knows, by the Apple ones of the same language. The others have the same signs at the same places, or no twin in macOS.
    private static let twins = [
        "com.apple.keylayout.French": "com.apple.keylayout.French-PC",
        "com.apple.keylayout.French-numerical": "com.apple.keylayout.French-PC",
        "com.apple.keylayout.ABC-AZERTY": "com.apple.keylayout.French-PC",
        "com.apple.keylayout.British": "com.apple.keylayout.British-PC",
    ]
}

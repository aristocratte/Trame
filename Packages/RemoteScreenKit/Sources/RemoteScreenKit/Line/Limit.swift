/// What a machine may make this Mac hold. QEMU stays far below: only one that lies goes over.
enum Limit {
    /// QEMU goes up to 5120 × 2160.
    static let side = 8192
    static let pixels = 16_777_216
    static let pointerSide = 512
    /// Bytes of a name or of a reason.
    static let words = 4096
    static let clipboard = 1 << 20
    /// Characters typed for the person in one go: a quarter of an hour of typing.
    static let typed = 32_768
}

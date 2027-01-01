/// The ways of sending a part of the picture, what suits QEMU and this Mac best first.
enum Encoding: Int32, CaseIterable, Sendable {
    case copy = 1
    case tight = 7
    case zrle = 16
    case hextile = 5
    case raw = 0
}

/// What the machine says by the same way, and is no part of the picture.
enum News: Int32, CaseIterable, Sendable {
    /// The rectangles are over, however many were announced.
    case lastRectangle = -224
    case size = -223
    case sizeAndScreens = -308
    case pointerShapeWithAlpha = -314
    case pointerShape = -239
    /// Whether the machine wants to know where the pointer is, or how far it goes.
    case pointerMotion = -257
    /// The machine takes the place of a key, whatever it types here.
    case scanCodes = -258
    /// What is lit on the keyboard of the machine.
    case locks = -261
}

/// How the pictures should be made. Only ever said to the machine, which does what it wants with it.
enum Wish: Int32, CaseIterable, Sendable {
    /// The second of nine steps: QEMU takes longer to compress more than a line of today takes to carry it.
    case lightCompression = -254
    /// The eighth of nine steps. QEMU makes photos only of what moves like a film, and sends it as it is once it stops. On Proxmox it makes none.
    case finePhotos = -24
}

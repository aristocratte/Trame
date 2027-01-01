import CoreGraphics
import Foundation

/// Talks with the machine, away from the main thread: asks for what changed, and puts it in the picture.
actor Conversation {
    // Of its own, so that a picture hard to read never takes the threads of the rest of the app.
    private let queue = DispatchSerialQueue(label: "RemoteScreenKit.Conversation", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let wire: Wire
    private let outbox: Outbox
    private let stage: Stage
    private let password: String

    private let zrle: ZRLE
    private let tight: Tight
    private var ring = PictureRing()
    /// Some things are said in QEMU's own way.
    private var isQEMU = false

    init(output: AsyncThrowingStream<Data, any Error>, password: String, outbox: Outbox, stage: Stage) throws {
        (wire, zrle, tight) = (Wire(output), try ZRLE(), try Tight())
        (self.password, self.outbox, self.stage) = (password, outbox, stage)
    }

    /// Goes on until the machine hangs up, which it says by throwing `Wire.HungUp` like any other end.
    func hold() async throws -> Never {
        let greeting = try await Greeting(from: wire, answers: outbox, password: password)
        isQEMU = greeting.isQEMU
        var canvas = try Canvas(width: greeting.width, height: greeting.height)
        stage.set { $0.size = CGSize(width: canvas.width, height: canvas.height) }
        outbox.post(.pixelFormat, .encodings)
        ask(canvas, onlyChanges: false)

        while true {
            switch try await wire.u8() {
            case 0: try await update(&canvas)
            // The colours of a palette, that this side never asks for.
            case 1:
                try await wire.skip(3)
                try await wire.skip(wire.u16() * 6)
            // The bell.
            case 2: break
            case 3: try await clipboard()
            case let kind: throw Fault.nonsense("un message inconnu, \(kind)")
            }
        }
    }

    private func ask(_ canvas: Canvas, onlyChanges: Bool) {
        outbox.post(.look(width: canvas.width, height: canvas.height, onlyChanges: onlyChanges))
    }

    private func update(_ canvas: inout Canvas) async throws {
        try await wire.skip(1)
        let count = try await wire.u16()
        // QEMU speaks of its pointer or of its size without being asked: the question still waits for its picture then.
        var isAnswer = count == 0
        if isAnswer { ask(canvas, onlyChanges: true) }
        for _ in 0..<count {
            let area = try await Area(from: wire), number = try await wire.s32()
            if let encoding = Encoding(rawValue: number) {
                try canvas.check(area)
                if !isAnswer {
                    // The next picture can be made while this one is still coming.
                    isAnswer = true
                    ask(canvas, onlyChanges: true)
                }
                try await draw(area, encoding, on: canvas)
                canvas.touch(area)
            } else if let news = News(rawValue: number) {
                if news == .lastRectangle { break }
                try await hear(news, area, &canvas)
            } else {
                throw Fault.nonsense("un rectangle codé d’une façon inconnue, \(number)")
            }
        }
        guard isAnswer else { return }
        let picture = try ring.picture(of: canvas, besides: stage.shown)
        stage.set { ($0.picture, $0.size) = (picture, picture.size) }
    }

    private func draw(_ area: Area, _ encoding: Encoding, on canvas: Canvas) async throws {
        switch encoding {
        case .raw: try await canvas.draw(from: wire, in: area)
        case .copy:
            let source = Area(x: try await wire.u16(), y: try await wire.u16(), width: area.width, height: area.height)
            try canvas.check(source)
            canvas.copy(fromX: source.x, y: source.y, to: area)
        case .hextile: try await Hextile.draw(area, from: wire, on: canvas)
        case .zrle: try await zrle.draw(area, from: wire, on: canvas)
        case .tight: try await tight.draw(area, from: wire, on: canvas)
        }
    }

    private func hear(_ news: News, _ area: Area, _ canvas: inout Canvas) async throws {
        switch news {
        case .lastRectangle: break
        case .size: try resize(&canvas, to: area)
        case .sizeAndScreens:
            let screens = Int(try await wire.u8())
            try await wire.skip(3 + screens * 16)
            try resize(&canvas, to: area)
        case .pointerShape:
            let shape = try await PointerShape(from: wire, in: area)
            stage.set { $0.pointer = shape }
        case .pointerShapeWithAlpha:
            let shape = try await PointerShape(withAlphaFrom: wire, in: area, isQEMU: isQEMU)
            stage.set { $0.pointer = shape }
        case .pointerMotion: stage.set { $0.wantsMoves = area.x == 0 }
        case .scanCodes: stage.set { $0.takesScanCodes = true }
        case .locks:
            let locks = Locks(rawValue: try await wire.u8()).intersection([.scroll, .num, .caps])
            stage.set { $0.locks = locks }
        }
    }

    /// QEMU also tells the size when it has not changed.
    private func resize(_ canvas: inout Canvas, to area: Area) throws {
        guard area.width != canvas.width || area.height != canvas.height else { return }
        canvas = try Canvas(width: area.width, height: area.height, keeping: canvas)
        ring = PictureRing()
    }

    /// What was copied on the machine stays there: nothing is taken from it without being asked for.
    private func clipboard() async throws {
        try await wire.skip(3)
        let count = Int(try await wire.u32())
        guard count <= Limit.clipboard else { throw Fault.nonsense("un presse-papiers de \(count) octets") }
        try await wire.skip(count)
    }
}

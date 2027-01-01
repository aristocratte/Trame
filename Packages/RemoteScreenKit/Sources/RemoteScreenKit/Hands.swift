import Observation

/// What this side does on the machine, with its keyboard and its pointer, as long as the conversation lasts.
@MainActor @Observable
final class Hands {
    @ObservationIgnored var kind = RemoteKeyboard.likeThisMac { didSet { layoutOfThisMac = nil } }
    @ObservationIgnored private let outbox: Outbox
    @ObservationIgnored private var keyboard = Keyboard()
    @ObservationIgnored private var layoutOfThisMac: String?
    @ObservationIgnored private var pointer = Pointer()
    @ObservationIgnored private var scene = Stage.Scene()
    /// What waits to be typed, one character after the other. What the person presses meanwhile comes after it.
    @ObservationIgnored private var text: ArraySlice<[RemoteStroke]> = []
    private(set) var isTyping = false
    /// The machine has no tablet: it wants to know how far the pointer goes, not where it is.
    private(set) var wantsMoves = false

    init(outbox: Outbox) { self.outbox = outbox }

    /// The machine has told more about itself.
    func learn(_ news: Stage.Scene) {
        // Said only when it changes: what was done since then must not be forgotten.
        if news.locks != scene.locks { keyboard.locks = news.locks }
        if news.wantsMoves != wantsMoves {
            wantsMoves = news.wantsMoves
            pointer.count(inMoves: wantsMoves)
        }
        keyboard.takesPlaces = news.takesScanCodes
        scene = news
    }

    func hold(_ modifiers: Modifiers, keysSeen: UInt32) { send(keyboard.hold(modifiers, keysSeen: keysSeen)) }

    /// - Parameter text: what a program wants typed, whatever is printed on the key.
    func press(_ key: UInt16, isISO: Bool, saying text: String? = nil) {
        readLayouts()
        if let text, !keyboard.prints(text, on: key) { return type(text) }
        send(keyboard.press(key, isISO: isISO))
    }

    func release(_ key: UInt16) { send(keyboard.release(key)) }

    func pressTogether(_ keys: [RemoteKey]) {
        readLayouts()
        send(keyboard.pressTogether(keys))
    }

    /// Somebody is looking again, and wants to see how things are now.
    func wake() { send(keyboard.nudge) }

    /// Nothing stays pressed once this side looks elsewhere.
    func letGo() {
        send(keyboard.letGo())
        send(pointer.letGo())
    }

    func type(_ more: String) {
        readLayouts()
        text += more.prefix(Limit.typed).map { keyboard.type($0) }
        guard !isTyping else { return }
        isTyping = true
        Task {
            while let strokes = text.popFirst() {
                outbox.post(strokes.map { .key($0) })
                // QEMU gives the machine a key every 10 ms, and forgets those it can no longer keep waiting.
                try? await Task.sleep(for: .milliseconds(max(30, strokes.count * 12)))
            }
            isTyping = false
        }
    }

    func stopTyping() { text = [] }

    func move(to place: (x: Int, y: Int)) { send(pointer.move(toX: place.x, y: place.y)) }
    func move(byX x: Double, y: Double) { send(pointer.move(byX: x, y: y)) }

    func press(_ button: PointerButtons) {
        send(keyboard.useModifiers())
        send(pointer.press(button))
    }

    func release(_ button: PointerButtons) { send(pointer.release(button)) }

    func scroll(right: Double, down: Double, isSmooth: Bool) {
        let reports = pointer.scroll(right: right, down: down, isSmooth: isSmooth)
        guard !reports.isEmpty else { return }
        send(keyboard.useModifiers())
        send(reports)
    }

    /// The layout of this Mac can change at any time, from its menu bar.
    private func readLayouts() {
        guard let id = KeyboardLayout.chosen, id != layoutOfThisMac else { return }
        layoutOfThisMac = id
        guard let mac = KeyboardLayout(id: id) else { return keyboard.layouts = nil }
        keyboard.layouts = (mac, KeyboardLayout(id: kind.layout(besides: id)) ?? mac)
    }

    private func send(_ strokes: [RemoteStroke]) {
        guard !strokes.isEmpty else { return }
        if isTyping { text.append(strokes) } else { outbox.post(strokes.map { .key($0) }) }
    }

    private func send(_ reports: [PointerReport]) { outbox.post(reports.map { .pointer($0) }) }
}

import AppKit
import Testing
@testable import RemoteScreenKit

/// The view in a window that is never put on a screen, with events that nobody made with a hand.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1))) struct ViewTests {
    private let machine = TestMachine()
    private let screen = RemoteScreen()
    private let surface: ScreenSurface
    private let window: NSWindow

    init() {
        _ = NSApplication.shared
        surface = ScreenSurface(screen)
        window = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = surface
    }

    /// A machine of 200 × 150 pixels, two points each, that wants to know the place of a key.
    private func open() async throws -> Task<Void, Never> {
        let conversation = screen.start(with: machine)
        try await machine.letIn(width: 200, height: 150)
        // The picture comes last: once it is there, all of it was heard.
        let dot = Area(x: 0, y: 0, width: 1, height: 1)
        machine.say(Speech.update(Speech.rectangle(dot, .scanCodes), Speech.rectangle(dot, .raw, [0, 0, 0, 0])))
        while screen.picture == nil { try await Task.sleep(for: .milliseconds(1)) }
        return conversation
    }

    private func key(_ code: UInt16, _ text: String = "", _ flags: UInt = 0, isDown: Bool = true) -> NSEvent {
        NSEvent.keyEvent(
            with: isDown ? .keyDown : .keyUp, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: flags), timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code
        )!
    }

    private func mouse(_ type: NSEvent.EventType, _ x: Double, _ y: Double) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: 300 - y), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!
    }

    private func stroke(_ keysym: UInt32, _ place: ScanCode, _ isDown: Bool) -> [UInt8] { RemoteStroke(key: RemoteKey(keysym: keysym), place: place, isDown: isDown).bytes }

    @Test func `keys go to the machine`() async throws {
        let conversation = try await open()
        surface.keyDown(with: key(36, "\r"))
        surface.keyUp(with: key(36, "\r", isDown: false))
        try await machine.expect(stroke(0xFF0D, .return, true) + stroke(0xFF0D, .return, false))
        // Escape and Return would press the buttons of the page: they are taken before it sees them.
        #expect(surface.performKeyEquivalent(with: key(53, "\u{1B}")))
        try await machine.expect(stroke(0xFF1B, 0x01, true))
        // ⌘K is for the app, as long as it wants it.
        #expect(!surface.performKeyEquivalent(with: key(40, "k", 0x10_0108)))
        conversation.cancel()
    }

    /// As a password manager does: any text on the key that says A, from a program that has a number.
    private func typed(_ text: String, by program: Int64) throws -> NSEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        event.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16))
        event.setIntegerValueField(.eventSourceUnixProcessID, value: program)
        event.flags = []
        return try #require(NSEvent(cgEvent: event))
    }

    @Test func `a text typed by a program is typed as it is, not as the key says`() async throws {
        let conversation = try await open()
        surface.keyDown(with: try typed(" ", by: 4242))
        try await machine.expect(stroke(0x20, .space, true) + stroke(0x20, .space, false))
        conversation.cancel()
    }

    @Test func `what is held is let go with the keyboard`() async throws {
        let conversation = try await open()
        surface.keyDown(with: key(123, "", 0x2_0104))
        try await machine.expect(stroke(0xFFE2, .rightShift, true) + stroke(0xFF51, 0xCB, true))
        #expect(window.firstResponder === surface)
        window.makeFirstResponder(nil)
        try await machine.expect(stroke(0xFF51, 0xCB, false) + stroke(0xFFE2, .rightShift, false))
        conversation.cancel()
    }

    @Test func `the pointer is where the hand is, in pixels of the machine`() async throws {
        let conversation = try await open()
        surface.mouseMoved(with: mouse(.mouseMoved, 101, 61))
        surface.mouseDown(with: mouse(.leftMouseDown, 101, 61))
        // Far outside of the window: the nearest pixel.
        surface.mouseDragged(with: mouse(.leftMouseDragged, 1000, -50))
        surface.mouseUp(with: mouse(.leftMouseUp, 1000, -50))
        surface.rightMouseDown(with: mouse(.rightMouseDown, 0, 0))
        try await machine.expect([5, 0, 0, 50, 0, 30] + [5, 1, 0, 50, 0, 30] + [5, 1, 0, 199, 0, 0] + [5, 0, 0, 199, 0, 0] + [5, 0, 0, 0, 0, 0] + [5, 4, 0, 0, 0, 0])
        conversation.cancel()
    }

    @Test func `a click in a text console leaves the pointer to this Mac`() async throws {
        let conversation = try await open()
        // Nothing in the machine uses its tablet: QEMU asks how far the pointer goes.
        machine.say(Speech.update(Speech.rectangle(Area(x: 0, y: 0, width: 200, height: 150), .pointerMotion)))
        while screen.hands?.wantsMoves != true { try await Task.sleep(for: .milliseconds(1)) }
        surface.mouseDown(with: mouse(.leftMouseDown, 101, 61))
        try await machine.expect([5, 1, 0x7F, 0xFF, 0x7F, 0xFF])
        #expect(!screen.holdsPointer)
        conversation.cancel()
    }

    @Test func `the wheel`() async throws {
        let conversation = try await open()
        let turn = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 1, wheel2: 0, wheel3: 0))
        // Else it happens where the pointer of this Mac is now.
        turn.location = CGPoint(x: -9000, y: -9000)
        surface.scrollWheel(with: try #require(NSEvent(cgEvent: turn)))
        try await machine.expect([5, 8, 0, 0, 0, 0] + [5, 0, 0, 0, 0, 0])
        conversation.cancel()
    }

    @Test func `nothing is painted around the picture`() async throws {
        #expect(!surface.isOpaque)
        surface.displayIfNeeded()
        #expect(surface.layer?.backgroundColor == nil)
    }
}

/// Whether the machine is asked for what changes.
@MainActor @Suite(.timeLimit(.minutes(1))) struct WatchedTests {
    private let screen = RemoteScreen()
    private let machine = TestMachine()
    private let picture = Speech.update(Speech.rectangle(Area(x: 0, y: 0, width: 1, height: 1), .raw, [0, 0, 0, 0]))
    private let question = ClientMessage.look(width: 64, height: 48, onlyChanges: true).bytes

    @Test func `nobody looks, nothing is asked`() async throws {
        let view = NSObject(), other = NSObject()
        let conversation = screen.start(with: machine)
        // The first picture is asked for all the same: it is there when somebody comes.
        try await machine.letIn()
        machine.say(picture)
        while screen.picture == nil { try await Task.sleep(for: .milliseconds(1)) }
        // What is typed goes out before the question, which still waits.
        screen.press([.control])
        try await machine.expect(RemoteStroke(key: .control).bytes + RemoteStroke(key: .control).up.bytes)
        screen.look(true, from: ObjectIdentifier(view))
        try await machine.expect(question)

        // Seen twice, then once: it goes on.
        screen.look(true, from: ObjectIdentifier(other))
        screen.look(false, from: ObjectIdentifier(view))
        machine.say(picture)
        try await machine.expect(question)
        screen.look(false, from: ObjectIdentifier(other))
        machine.say(picture)
        try await Task.sleep(for: .milliseconds(30))
        screen.look(true, from: ObjectIdentifier(view))
        try await machine.expect(question)
        // One question only, however often somebody came and went.
        screen.press([.alt])
        try await machine.expect(RemoteStroke(key: .alt).bytes)
        conversation.cancel()
    }

    @Test func `a machine left alone is woken when somebody comes back`() async throws {
        let conversation = screen.start(with: machine)
        try await machine.letIn()
        machine.say(Speech.update(Speech.rectangle(Area(x: 0, y: 0, width: 1, height: 1), .scanCodes), Speech.rectangle(Area(x: 0, y: 0, width: 1, height: 1), .raw, [0, 0, 0, 0])))
        while screen.picture == nil { try await Task.sleep(for: .milliseconds(1)) }
        screen.look(true, from: ObjectIdentifier(machine))
        // A key that was never down goes up.
        try await machine.expect(question + [255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        conversation.cancel()
    }

    @Test func `a silence is broken, whether somebody looks or not`() async throws {
        for isWatched in [true, false] {
            let outbox = Outbox()
            outbox.watch(isWatched)
            outbox.post(.look(width: 64, height: 48, onlyChanges: true))
            let left = outbox.takeAll().count
            #expect(left == (isWatched ? 1 : 0))
            let keeping = Task { try await outbox.breakSilence(every: .milliseconds(20)) }
            var said: [ClientMessage] = []
            while said.isEmpty {
                try await Task.sleep(for: .milliseconds(2))
                said = outbox.takeAll()
            }
            #expect(said == [.stillHere])
            keeping.cancel()
        }
    }
}

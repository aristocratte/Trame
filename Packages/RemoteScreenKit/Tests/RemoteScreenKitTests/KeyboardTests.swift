import Testing
@testable import RemoteScreenKit

/// An Apple keyboard, French as its keys say, in front of a machine that has the one of a PC.
@MainActor struct KeyboardTests {
    private var keyboard = Keyboard()
    private var guest = GuestKeyboard.french
    private var seen: UInt32 = 0

    init() throws {
        let mac = try #require(KeyboardLayout(id: "com.apple.keylayout.French"))
        keyboard.layouts = (mac, try #require(KeyboardLayout(id: RemoteKeyboard.likeThisMac.layout(besides: "com.apple.keylayout.French"))))
        keyboard.takesPlaces = true
        keyboard.locks = []
    }

    /// Presses a key and lets go of it, with what is held.
    private mutating func press(_ key: UInt16, _ modifiers: Modifiers = []) {
        guest.feel(keyboard.hold(modifiers, keysSeen: seen))
        seen += 1
        guest.feel(keyboard.press(key, isISO: true))
        guest.feel(keyboard.release(key))
        guest.feel(keyboard.hold(modifiers.intersection(.capsLock), keysSeen: seen))
    }

    @Test mutating func `a key is known to print what it prints, and nothing else`() {
        #expect(keyboard.prints("q", on: 0) && keyboard.prints("a", on: 12) && !keyboard.prints("a", on: 0) && !keyboard.prints("mot de passe", on: 0))
        _ = keyboard.hold(.shift, keysSeen: 0)
        #expect(keyboard.prints("Q", on: 0) && !keyboard.prints("q", on: 0))
        _ = keyboard.hold(.capsLock, keysSeen: 1)
        #expect(keyboard.prints("Q", on: 0))
        keyboard.layouts = nil
        #expect(keyboard.prints("a", on: 0))
    }

    /// The keys that type, from the top left to the bottom right, as Apple numbers them.
    private nonisolated static let rows: [(keys: [UInt16], alone: String, shift: String)] = [
        ([10, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24], "@&é\"'(§è!çà)-", "#1234567890°_"),
        ([12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30], "azertyuiop^$", "AZERTYUIOP¨*"),
        ([0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39, 42], "qsdfghjklmù`", "QSDFGHJKLM%£"),
        ([50, 6, 7, 8, 9, 11, 45, 46, 43, 47, 44], "<wxcvbn,;:=", ">WXCVBN?./+"),
    ]

    @Test(arguments: rows) mutating func `what is printed on a key is what the machine types`(keys: [UInt16], alone: String, shift: String) {
        for key in keys { press(key) }
        #expect(guest.text == alone)
        guest.forget()
        for (index, key) in keys.enumerated() { press(key, index.isMultiple(of: 2) ? .shift : .rightShift) }
        #expect(guest.text == shift)
        #expect(guest.down.isEmpty)
    }

    @Test(arguments: [Modifiers.option, .rightOption]) mutating func `the signs a Mac has behind ⌥`(option: Modifiers) {
        press(23, option); press(23, [option, .shift]); press(27, option); press(27, [option, .shift])
        press(37, [option, .shift]); press(47, [option, .shift]); press(45, option); press(30, option)
        #expect(guest.text == "{[}]|\\~€")
        // Alt must not have been seen by the machine: alone, it opens a menu.
        #expect(guest.menus == 0)
        #expect(guest.down.isEmpty)
    }

    @Test mutating func `with an American keyboard, still what is printed on the keys`() throws {
        keyboard.layouts?.machine = try #require(KeyboardLayout(id: RemoteKeyboard.american.layout(besides: "com.apple.keylayout.French")))
        guest = .american
        press(12); press(0); press(6); press(41); press(12, .shift)
        press(18); press(18, .shift); press(10); press(10, .shift); press(28); press(24); press(24, .shift); press(23, .option); press(37, [.option, .shift]); press(45, .option)
        #expect(guest.text == "aqwmA&1@#!-_{|~")
    }

    @Test mutating func `a shortcut is the letter on the key`() {
        press(8, .control); press(0, .control); press(24, .control); press(12, [.control, .shift]); press(3, .option); press(45, [.control, .option]); press(37, .command)
        #expect(guest.shortcuts == ["⌃c", "⌃q", "⌃-", "⌃⇧a", "⌥f", "⌃⌥n", "⌘l"])
        #expect(guest.text.isEmpty)
        #expect(guest.down.isEmpty)
    }

    @Test mutating func `AltGr as on a PC`() {
        // À, with the right ⌥: a Mac has nothing that programs need there, a PC has @.
        press(29, .rightOption); press(19, .rightOption); press(14, .rightOption)
        #expect(guest.text == "@~€")
    }

    @Test mutating func `⌘ and ⌥ alone open the menus of the machine`() {
        for modifier in [Modifiers.command, .option] {
            guest.feel(keyboard.hold(modifier, keysSeen: 7))
            #expect(guest.down.isEmpty)
            guest.feel(keyboard.hold([], keysSeen: 7))
        }
        #expect(guest.menus == 2)
    }

    @Test mutating func `a shortcut of the app is not for the machine`() {
        // ⌘K: the app takes the key, that never comes here. It only shows in how many keys this Mac has seen.
        guest.feel(keyboard.hold(.command, keysSeen: 7))
        guest.feel(keyboard.hold([], keysSeen: 8))
        // ⌥⌘: two together are no menu either.
        guest.feel(keyboard.hold(.option, keysSeen: 8))
        guest.feel(keyboard.hold([.option, .command], keysSeen: 8))
        guest.feel(keyboard.hold(.command, keysSeen: 8))
        guest.feel(keyboard.hold([], keysSeen: 8))
        #expect(guest.menus == 0)
        #expect(guest == .french)
    }

    @Test mutating func `a click takes ⌘ and ⌥ with it`() {
        guest.feel(keyboard.hold(.command, keysSeen: 7))
        guest.feel(keyboard.useModifiers())
        #expect(guest.down == [.super])
        guest.feel(keyboard.hold([], keysSeen: 7))
        #expect(guest.down.isEmpty)
    }

    @Test mutating func `everything is let go when the window goes to the back`() {
        guest.feel(keyboard.hold([.rightShift, .control], keysSeen: 0))
        guest.feel(keyboard.press(12, isISO: true))
        guest.feel(keyboard.press(123, isISO: true))
        #expect(guest.down.count == 4)
        guest.feel(keyboard.letGo())
        #expect(guest.down.isEmpty)
        // A key that goes up later is no news. What is still held is told again with the next key.
        #expect(keyboard.release(12).isEmpty)
        guest.feel(keyboard.hold(.rightShift, keysSeen: 0))
        #expect(guest.down == [.rightShift])
    }

    @Test mutating func `a key that is held goes down again and again, and up once`() {
        let strokes = (0..<3).flatMap { _ in keyboard.press(12, isISO: true) } + keyboard.release(12)
        #expect(strokes.map(\.isDown) == [true, true, true, false])
        #expect(Set(strokes.map(\.place)) == [0x10])
        // Also one that needs other modifiers over there: @ is AltGr and à.
        for _ in 0..<3 { guest.feel(keyboard.press(10, isISO: true)) }
        #expect(guest.text == "@@@")
        #expect(guest.down.isEmpty)
    }

    @Test mutating func `caps lock is what it is on this Mac`() {
        press(12, .capsLock); press(12, .capsLock)
        #expect(guest.text == "AA")
        // The machine says it: nothing more to do.
        keyboard.locks = .caps
        press(12, .capsLock); press(12)
        #expect(guest.text == "AAAa")
        keyboard.locks = []
        // It was changed over there.
        guest.feel([RemoteStroke(key: .unknown, place: .capsLock)])
        keyboard.locks = .caps
        press(12)
        #expect(guest.text == "AAAaa")
    }

    @Test mutating func `a machine that never says what is lit gets the key when it is pressed`() {
        keyboard.locks = nil
        press(12, .capsLock); press(12, .capsLock); press(12)
        #expect(guest.text == "AAa")
    }

    @Test mutating func `the keypad types digits`() {
        #expect(keyboard.press(83, isISO: true).map(\.place) == [.numLock, .numLock, 0x4F])
        // Not twice, even if the machine says nothing.
        #expect(keyboard.press(84, isISO: true).map(\.place) == [0x50])
        keyboard.locks = .num
        #expect(keyboard.press(65, isISO: true).map(\.place) == [0x53])
        keyboard.locks = []
        #expect(keyboard.press(69, isISO: true).map(\.place) == [0x4E])
    }

    @Test mutating func `a text is typed whatever is held`() {
        guest.feel(keyboard.hold([.rightShift, .capsLock], keysSeen: 0))
        guest.forget()
        for character in "Mot_de-passe: {42}\t@é\r\nÊtre où, garçon ~/#€" { guest.feel(keyboard.type(character)) }
        #expect(guest.text == "Mot_de-passe: {42}\t@é\n^Etre où, garçon ~/#€")
        #expect(guest.down == [.rightShift])
    }

    @Test func `keys pressed together`() {
        let strokes = keyboard.pressTogether([.control, .alt, .delete])
        #expect(strokes.map(\.place) == [.control, .alt, 0xD3, 0xD3, .alt, .control])
        #expect(strokes.map(\.isDown) == [true, true, true, false, false, false])
        #expect(keyboard.pressTogether([.alt, .function(4)])[1].place == 0x3E)
        #expect(keyboard.pressTogether([.control, RemoteKey(keysym: 0x61)])[1].place == 0x10)
    }

    @Test mutating func `a key goes down by what it types, and up by what it types alone`() {
        // On a French PC, 5 is ⇧( and [ is AltGr(.
        _ = keyboard.hold(.shift, keysSeen: 0)
        #expect((keyboard.press(23, isISO: true) + keyboard.release(23)).map(\.key.keysym) == [0x35, 0x28])
        #expect(keyboard.type("[").filter { $0.place == 0x06 }.map(\.key.keysym) == [0x5B, 0x28])
        _ = keyboard.hold([], keysSeen: 0)
        // Not the name of an accent that waits, which QEMU does not know.
        #expect((keyboard.press(33, isISO: true) + keyboard.release(33)).map(\.key.keysym) == [0x5E, 0x5E])
    }

    @Test mutating func `a machine that only wants to know what is typed`() {
        keyboard.takesPlaces = false
        let strokes = keyboard.hold([.shift, .capsLock], keysSeen: 0) + keyboard.press(23, isISO: true) + keyboard.press(123, isISO: true)
        #expect(strokes.allSatisfy { $0.place == nil })
        #expect(strokes.map(\.key.keysym) == [0xFFE1, 0xFFE5, 0xFFE5, 0x35, 0xFF51])
        _ = keyboard.letGo()
        #expect(keyboard.press(12, isISO: true).map(\.key.keysym) == [0x41])
        #expect(keyboard.press(33, isISO: true).map(\.key.keysym) == [0xFE52])
    }

    @Test func `keys as bytes`() {
        let right = RemoteStroke(key: RemoteKey(keysym: 0xFF53), place: 0xCD)
        #expect(right.bytes == [255, 0, 0, 1, 0, 0, 0xFF, 0x53, 0, 0, 0, 0xCD])
        #expect(right.up.bytes == [255, 0, 0, 0, 0, 0, 0xFF, 0x53, 0, 0, 0, 0xCD])
        #expect(RemoteStroke(key: RemoteKey(keysym: 0x41)).bytes == [4, 1, 0, 0, 0, 0, 0, 0x41])
    }

    @Test(arguments: [("a", 0x61), ("é", 0xE9), ("€", 0x20AC), ("œ", 0x0100_0153), ("я", 0x0100_044F)]) func `the name of a letter`(letter: Character, keysym: UInt32) {
        let key = RemoteKey(typing: KeyboardLayout.Letter(character: letter))
        #expect(key.keysym == keysym)
        #expect(key.letter?.character == letter)
    }

    @Test func `an accent that waits has a name of its own`() {
        #expect(keyboard.layouts?.mac.letter(KeyboardLayout.Touch(key: 33)).map(RemoteKey.init(typing:)) == RemoteKey(keysym: 0xFE52))
    }

    @Test func `the two keys a Mac numbers the other way round`() {
        #expect(ScanCode(macKey: 10, isISO: true) == 0x29)
        #expect(ScanCode(macKey: 50, isISO: true) == 0x56)
        #expect(ScanCode(macKey: 50, isISO: false) == 0x29)
    }
}

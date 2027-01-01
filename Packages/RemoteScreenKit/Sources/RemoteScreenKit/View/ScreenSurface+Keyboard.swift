import AppKit
import Carbon

extension ScreenSurface {
    override func keyDown(with event: NSEvent) {
        // The only way to stop a text that was pasted by mistake.
        if screen.isTyping, event.keyCode == kVK_Escape { return screen.stopTyping() }
        follow(event)
        screen.hands?.press(event.keyCode, isISO: event.comesFromISO, saying: event.textOfProgram)
    }

    override func keyUp(with event: NSEvent) {
        follow(event)
        screen.hands?.release(event.keyCode)
    }

    override func flagsChanged(with event: NSEvent) {
        follow(event)
        // Pressed together, they give the pointer back, as in every window of a machine.
        if event.modifierFlags.isSuperset(of: [.control, .option]) { keepPointer(false) }
    }

    /// What is not a shortcut of the app is for the machine: Escape, Return and ⌃ must not press the buttons of the page.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self, !event.modifierFlags.contains(.command), screen.hands != nil else {
            return super.performKeyEquivalent(with: event)
        }
        keyDown(with: event)
        return true
    }

    /// ⌘V: a machine has no other way to be given a text.
    @objc func paste(_ sender: Any?) {
        if let text = NSPasteboard.general.string(forType: .string) { screen.type(text) }
    }

    /// Modifiers can change while another window has the keyboard: each event says what is held.
    func follow(_ event: NSEvent) {
        screen.hands?.hold(event.modifierFlags.modifiers, keysSeen: CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown))
    }
}

extension ScreenSurface: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(paste) || screen.hands != nil && NSPasteboard.general.canReadObject(forClasses: [NSString.self])
    }
}

extension NSEvent {
    /// What a program types by itself: a password manager, an abbreviation that unfolds. It says which text, on any key, usually the one that says A.
    fileprivate var textOfProgram: String? {
        guard let cgEvent, cgEvent.getIntegerValueField(.eventSourceUnixProcessID) > 0, modifierFlags.isDisjoint(with: [.control, .command, .function]),
              let text = characters, let first = text.unicodeScalars.first, first.value >= 32, first.value != 127 else { return nil }
        return text
    }

    /// A Mac numbers two keys the other way round on a keyboard with a key next to the left shift.
    fileprivate var comesFromISO: Bool {
        let kind = cgEvent?.getIntegerValueField(.keyboardEventKeyboardType) ?? Int64(LMGetKbdType())
        return KBGetLayoutType(Int16(truncatingIfNeeded: kind == 0 ? Int64(LMGetKbdType()) : kind)) == PhysicalKeyboardLayoutType(kKeyboardISO)
    }
}

extension NSEvent.ModifierFlags {
    /// Left and right are told apart by bits that AppKit gives without a name, those of `NX_DEVICELSHIFTKEYMASK` and the like.
    var modifiers: Modifiers {
        var found: Modifiers = contains(.capsLock) ? .capsLock : []
        for (flag, sides) in Self.sides where contains(flag) {
            let held = sides.filter { rawValue & $0.bit != 0 }
            // A key made up by a program has no side.
            found.formUnion(held.isEmpty ? sides[0].modifier : Modifiers(held.map(\.modifier)))
        }
        return found
    }

    private static let sides: [(NSEvent.ModifierFlags, [(bit: UInt, modifier: Modifiers)])] = [
        (.shift, [(0x02, .shift), (0x04, .rightShift)]), (.control, [(0x01, .control), (0x2000, .rightControl)]),
        (.option, [(0x20, .option), (0x40, .rightOption)]), (.command, [(0x08, .command), (0x10, .rightCommand)]),
    ]
}

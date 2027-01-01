import AppKit
import Carbon.HIToolbox

extension TerminalSurface {
    override func keyDown(with event: NSEvent) {
        keepCursorLit()
        NSCursor.setHiddenUntilMouseMoves(true)
        // Those belong to the app: ⌘+ and ⌘− too.
        guard !event.modifierFlags.contains(.command) else { return super.keyDown(with: event) }
        // In the middle of a word, the arrows and Return choose how to write it.
        guard composition.isEmpty else { return interpretKeyEvents([event]) }

        let modifiers = KeyModifiers(event.modifierFlags)
        if let key = Key(event) {
            if !scroll(with: key, modifiers) { terminal.press(key, modifiers) }
        } else if modifiers.contains(.control) {
            if let letter = event.letterWithControl { terminal.type(String(letter)) }
        } else if event.isARepeat, let letters = event.characters {
            // A key held down repeats itself. The system would open its menu of accents.
            terminal.type(letters)
        } else {
            interpretKeyEvents([event])
        }
    }

    /// Shift and the keys that move by pages go through the history. A full-screen program keeps them.
    private func scroll(with key: Key, _ modifiers: KeyModifiers) -> Bool {
        guard modifiers == .shift, !screen.isOnOtherPage else { return false }
        let page = CGFloat(max(screen.size.rows - 1, 1)) * metrics.height
        switch key {
        case .pageUp: scroller.scroll(to: scroller.offset - page)
        case .pageDown: scroller.scroll(to: scroller.offset + page)
        case .home: scroller.scroll(to: 0)
        case .end: scroller.scroll(to: scroller.lastOffset)
        default: return false
        }
        return true
    }
}

extension KeyModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
    }
}

extension Key {
    /// `nil` for a key that writes a letter.
    init?(_ event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_UpArrow: self = .up
        case kVK_DownArrow: self = .down
        case kVK_RightArrow: self = .right
        case kVK_LeftArrow: self = .left
        case kVK_Home: self = .home
        case kVK_End: self = .end
        case kVK_Help: self = .insert
        case kVK_ForwardDelete: self = .delete
        case kVK_PageUp: self = .pageUp
        case kVK_PageDown: self = .pageDown
        case kVK_Delete: self = .backspace
        case kVK_Tab: self = .tab
        case kVK_Return: self = .enter
        case kVK_Escape: self = .escape
        case kVK_ANSI_KeypadEnter: self = .keypad("\r")
        case let code:
            if let number = Self.functions.firstIndex(of: code) {
                self = .function(number + 1)
            } else if event.modifierFlags.contains(.numericPad), let printed = event.charactersIgnoringModifiers?.first, printed.isASCII, !printed.isLetter {
                self = .keypad(printed)
            } else {
                return nil
            }
        }
    }

    private static let functions = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
        kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

extension NSEvent {
    /// What control makes of this key, wherever the letter is on this keyboard: `]` takes three keys on a French one, and there is no `c` on a Greek one.
    fileprivate var letterWithControl: Unicode.Scalar? {
        let written = characters(byApplyingModifiers: modifierFlags.subtracting(.control))
        for letters in [written, charactersIgnoringModifiers, Self.latinLetter(ofKey: keyCode)] {
            if let letter = letters?.unicodeScalars.first, letters?.unicodeScalars.count == 1, let code = letter.withControl { return code }
        }
        // Some keyboards have an idea of their own.
        return characters?.unicodeScalars.first.flatMap { $0.value < 0x20 ? $0 : nil }
    }

    /// The letter the same key has on the keyboard the Mac falls back to for shortcuts.
    private static func latinLetter(ofKey code: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var (pending, length) = (UInt32(0), 0)
        var letters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &pending, letters.count, &length, &letters
            )
        }
        return status == noErr && length > 0 ? String(utf16CodeUnits: letters, count: length) : nil
    }
}

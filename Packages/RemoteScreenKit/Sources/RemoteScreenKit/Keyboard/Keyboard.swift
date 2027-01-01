/// Turns the keys of this Mac into those of the machine, and knows which ones are down over there.
struct Keyboard {
    /// What is printed on the keys of this Mac, and on those the machine believes it has.
    var layouts: (mac: KeyboardLayout, machine: KeyboardLayout)?
    /// The machine wants to know which key it is, and makes what it wants of it. One that does not is told what the key types here.
    var takesPlaces = false
    /// What is lit on the machine, as far as it says or as it should be after the key that was sent. `nil` for one that never says.
    var locks: Locks?

    /// On this Mac.
    private var held: Modifiers = []
    /// On the machine.
    private var down: Modifiers = []
    private var keysDown: [UInt16: RemoteStroke] = [:]
    /// ⌥ or ⌘ on its own, with the number of keys this Mac had seen by then: a key like another if nothing else comes.
    private var alone: (modifier: Modifiers, keysSeen: UInt32)?

    /// Follows what is held on this Mac.
    ///
    /// ⌥ and ⌘ wait until something is done with them: a shortcut of the app, or a character that takes ⌥ on a Mac, is no business of the machine.
    mutating func hold(_ modifiers: Modifiers, keysSeen: UInt32) -> [RemoteStroke] {
        let changed = held.symmetricDifference(modifiers)
        var strokes: [RemoteStroke] = []
        for key in Modifiers.keys where changed.contains(key) {
            let waits = key.has([.options, .commands])
            if modifiers.contains(key) {
                alone = waits && held.isDisjoint(with: Modifiers(Modifiers.keys)) ? (key, keysSeen) : nil
                if !waits { strokes += press(key) }
            } else if down.contains(key) {
                strokes += lift(key)
            } else if let alone, alone == (key, keysSeen) {
                strokes += press(key) + lift(key)
            }
        }
        held = modifiers
        if changed.contains(.capsLock) { strokes += locks == nil ? tap(.capsLock) : light(.caps, held.contains(.capsLock)) }
        return strokes
    }

    /// ⌥ and ⌘ are for the machine after all: something was done with them that the app did not want.
    mutating func useModifiers() -> [RemoteStroke] {
        alone = nil
        return Modifiers.keys.flatMap { held.contains($0) && !down.contains($0) ? press($0) : [] }
    }

    /// A key that stays down comes again and again, and the machine is told each time. `isISO` for a keyboard with a key next to the left shift.
    mutating func press(_ key: UInt16, isISO: Bool) -> [RemoteStroke] {
        alone = nil
        if let stroke = keysDown[key] { return [stroke] }
        var strokes: [RemoteStroke] = []
        let stroke: RemoteStroke
        let place = ScanCode(macKey: key, isISO: isISO)
        if let place, RemoteKey(at: place) != nil {
            // The keypad of a Mac has no other use than digits.
            if place.needsNumLock { strokes += light(.num, true) }
            stroke = self.stroke(at: place)
        } else {
            strokes += light(.caps, held.contains(.capsLock))
            switch way(of: key, at: place) {
            case .withItsOwnModifiers(let touch, let letter): return strokes + type(letter, by: touch)
            case .withWhatIsHeld(let found): stroke = found
            case nil: return strokes
            }
        }
        strokes += useModifiers() + [stroke]
        // macOS does not say when a key goes up while ⌘ is held.
        if held.has(.commands) { return strokes + [stroke.up] }
        keysDown[key] = stroke
        return strokes
    }

    /// Whether a key of this Mac types that with what is held. One that is not known is believed to.
    func prints(_ text: String, on key: UInt16) -> Bool {
        guard let mac = layouts?.mac else { return true }
        let letter = mac.letter(KeyboardLayout.Touch(key: key, shift: held.has(.shifts), option: held.has(.options))).map { String($0.character) }
        return text == letter || held.contains(.capsLock) && text == letter?.uppercased()
    }

    mutating func release(_ key: UInt16) -> [RemoteStroke] { keysDown.removeValue(forKey: key).map { [$0.up] } ?? [] }

    /// A key that is none goes up, and does nothing. QEMU looks at its screen less and less while it is left alone, down to every three seconds: a key wakes it.
    var nudge: [RemoteStroke] { takesPlaces ? [RemoteStroke(key: .unknown, place: 0, isDown: false)] : [] }

    /// Nothing stays down on the machine: what is done next with this keyboard is for something else.
    mutating func letGo() -> [RemoteStroke] {
        let strokes = keysDown.values.map(\.up) + Modifiers.keys.flatMap { down.contains($0) ? lift($0) : [] }
        (keysDown, held, alone) = ([:], held.intersection(.capsLock), nil)
        return strokes
    }

    /// Types a character without a key of this Mac: by the accent it is made of if the machine has no key for it.
    mutating func type(_ character: Character) -> [RemoteStroke] {
        let place: ScanCode? = switch character { case "\n", "\r", "\r\n": .return; case "\t": .tab; case " ": .space; default: nil }
        if let place { return type(stroke(at: place)) }
        return light(.caps, false) + (machine?.touches(typing: character) ?? []).flatMap { type($0.letter, by: $0.touch) }
    }

    /// Presses keys together, then lets go of them in the other order.
    func pressTogether(_ keys: [RemoteKey]) -> [RemoteStroke] {
        let strokes = keys.map { key in
            if let place = key.place { return stroke(at: place) }
            return key.letter.flatMap { letter in machine?.touch(typing: letter).map { stroke(letter, on: $0.key) } } ?? RemoteStroke(key: key)
        }
        return strokes + strokes.reversed().map(\.up)
    }
}

extension Keyboard {
    /// A machine that is told what the keys type here has the keyboard of this Mac.
    private var machine: KeyboardLayout? { takesPlaces ? layouts?.machine : layouts?.mac }

    private enum Way {
        case withWhatIsHeld(RemoteStroke)
        case withItsOwnModifiers(KeyboardLayout.Touch, KeyboardLayout.Letter)
    }

    /// How the machine is made to type what is printed on a key of this Mac.
    private func way(of key: UInt16, at place: ScanCode?) -> Way? {
        let touch = KeyboardLayout.Touch(key: key, shift: held.has(.shifts), option: held.has(.options))
        let isShortcut = held.has([.controls, .commands])
        if let machine, !isShortcut, let letter = layouts?.mac.letter(touch), !touch.option || letter.isSymbol {
            // The same key does it on the machine, or another.
            if machine.letter(touch) == letter, !touch.option { return .withWhatIsHeld(stroke(letter, on: key)) }
            if let there = machine.touch(typing: letter) {
                let isHeld = there.shift == touch.shift && !there.option && !touch.option
                return isHeld ? .withWhatIsHeld(stroke(letter, on: there.key)) : .withItsOwnModifiers(there, letter)
            }
        }
        // ⌃C is the key that says C. AltGr is only known to those who have the keys of a PC in mind.
        let printed = layouts?.mac.letter(KeyboardLayout.Touch(key: key))
        if let machine, !held.contains(.rightOption), let printed, let there = machine.touch(typing: printed), !there.shift, !there.option {
            return .withWhatIsHeld(stroke(machine.letter(KeyboardLayout.Touch(key: there.key, shift: touch.shift)) ?? printed, on: there.key))
        }
        guard let place else { return nil }
        let typed = machine?.letter(KeyboardLayout.Touch(key: key, shift: touch.shift, option: held.contains(.rightOption))) ?? printed
        return .withWhatIsHeld(RemoteStroke(key: typed.map { RemoteKey(typing: $0.standing) } ?? .unknown, place: takesPlaces ? place : nil, bare: bare(key)))
    }

    /// The key of the machine that types a letter with what is held.
    private func stroke(_ letter: KeyboardLayout.Letter, on key: UInt16) -> RemoteStroke {
        guard takesPlaces, let machine else {
            let isCapital = held.contains(.capsLock) && letter.character.isLowercase
            return RemoteStroke(key: RemoteKey(typing: isCapital ? KeyboardLayout.Letter(character: Character(letter.character.uppercased())) : letter))
        }
        // An accent that waits has a name of its own, that QEMU does not know.
        return RemoteStroke(key: RemoteKey(typing: letter.standing), place: machine.place(of: key), bare: bare(key))
    }

    private func bare(_ key: UInt16) -> RemoteKey? { machine?.letter(KeyboardLayout.Touch(key: key)).map { RemoteKey(typing: $0.standing) } }

    /// A key that types nothing by itself.
    private func stroke(at place: ScanCode) -> RemoteStroke { RemoteStroke(key: RemoteKey(at: place) ?? .unknown, place: takesPlaces ? place : nil) }

    private mutating func type(_ letter: KeyboardLayout.Letter, by touch: KeyboardLayout.Touch) -> [RemoteStroke] {
        type(stroke(letter, on: touch.key), shift: touch.shift, altGr: touch.option)
    }

    /// Presses a key with these modifiers and no other, then puts back what was held.
    private mutating func type(_ stroke: RemoteStroke, shift: Bool = false, altGr: Bool = false) -> [RemoteStroke] {
        let inTheWay = down.subtracting([shift ? .shifts : [], altGr ? .rightOption : []])
        let missing: Modifiers = [shift && !down.has(.shifts) ? .shift : [], altGr && !down.contains(.rightOption) ? .rightOption : []]
        let (lifted, added) = (Modifiers.keys.filter(inTheWay.contains), Modifiers.keys.filter(missing.contains))
        var strokes = lifted.flatMap { lift($0) } + added.flatMap { press($0) }
        strokes += [stroke, stroke.up]
        return strokes + added.reversed().flatMap { lift($0) } + lifted.reversed().flatMap { press($0) }
    }

    private mutating func press(_ modifier: Modifiers) -> [RemoteStroke] {
        down.insert(modifier)
        return [stroke(at: modifier.place)]
    }

    private mutating func lift(_ modifier: Modifiers) -> [RemoteStroke] {
        down.remove(modifier)
        return [stroke(at: modifier.place).up]
    }

    private func tap(_ place: ScanCode) -> [RemoteStroke] { [stroke(at: place), stroke(at: place).up] }

    /// Presses the key of a lock if the machine has it the other way. Once is enough, even for a machine that does not answer.
    private mutating func light(_ lock: Locks, _ isLit: Bool) -> [RemoteStroke] {
        guard let locks, locks.contains(lock) != isLit else { return [] }
        self.locks = locks.symmetricDifference(lock)
        return tap(lock == .caps ? .capsLock : .numLock)
    }
}

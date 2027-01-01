// What a program switches on and off.
extension Screen {
    /// `CSI h` and `CSI l`, with a `?` for the switches that are DEC's or xterm's own.
    mutating func setModes(_ parameters: Parameters, isPrivate: Bool, to isOn: Bool) {
        for index in 0..<parameters.count {
            switch (parameters[index] ?? 0, isPrivate) {
            case (4, false): modes.inserts = isOn
            case (20, false): modes.linefeedReturns = isOn
            case (let number, true): setPrivateMode(number, to: isOn)
            default: break
            }
        }
    }

    /// Two that are asked for are left out on purpose: 3 would change the size of the window, and 12 would stop the cursor from blinking after every program.
    private mutating func setPrivateMode(_ number: Int, to isOn: Bool) {
        if let plainSwitch = Modes.plainSwitch(number) {
            modes[keyPath: plainSwitch] = isOn
            if plainSwitch == \.usesOrigin { move(toRow: 0, column: 0) }
        } else if let tracking = Modes.tracking(number) {
            modes.mouse = isOn ? tracking : .none
        } else if [47, 1047, 1049].contains(number) {
            if isOn { takeOtherPage() } else { giveOtherPageBack() }
        } else if number == 1048 {
            if isOn { saveCursor() } else { restoreCursor() }
        }
    }

    /// `CSI ? 1 $ p`: 1 for on, 2 for off, 0 for what is not known here.
    mutating func tellPrivateMode(_ number: Int) {
        let isOn: Bool? = if let plainSwitch = Modes.plainSwitch(number) {
            modes[keyPath: plainSwitch]
        } else if let tracking = Modes.tracking(number) {
            modes.mouse == tracking
        } else if [47, 1047, 1049].contains(number) {
            isOnOtherPage
        } else {
            nil
        }
        answer("\u{1B}[?\(number);\(isOn.map { $0 ? 1 : 2 } ?? 0)$y")
    }

    /// `CSI 5 SP q`: odd numbers blink, and zero is what the app prefers.
    mutating func setCursorShape(_ number: Int) {
        switch number {
        case 0...2: modes.cursorShape = .block
        case 3, 4: modes.cursorShape = .underline
        case 5, 6: modes.cursorShape = .bar
        default: return
        }
        modes.cursorBlinks = number == 0 || number % 2 == 1
    }

    /// `CSI ! p`: back to normal without losing what is on the screen. What `reset` begins with.
    mutating func resetGently() {
        pen = Pen()
        letters = CharacterSets()
        page.margins = 0..<size.rows
        page.saved = nil
        (modes.inserts, modes.usesOrigin, modes.wraps, modes.showsCursor) = (false, false, true, true)
        (modes.applicationCursorKeys, modes.applicationKeypad, modes.holdsDrawing) = (false, false, false)
    }
}

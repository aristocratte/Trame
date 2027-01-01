/// What the mouse did over the grid, for a program that asked to know.
struct MouseReport {
    enum Button: Int {
        case left = 0, middle, right
        case wheelUp = 64, wheelDown, wheelLeft, wheelRight
    }

    enum Event {
        case press(Button), release(Button)
        /// With the button that is held, if one is.
        case move(Button?)
    }

    var event: Event
    /// From 0.
    var column: Int
    var row: Int
    var modifiers: KeyModifiers = []

    /// `nil` for what the program did not ask for, or cannot be told.
    func words(_ modes: Modes) -> [UInt8]? {
        guard isWanted(by: modes.mouse) else { return nil }
        var isRelease = false
        var code: Int
        switch event {
        case .press(let button): code = button.rawValue
        case .release(let button): (code, isRelease) = (button.rawValue, true)
        case .move(let button): code = 32 + (button?.rawValue ?? 3)
        }
        if modes.reportsMouseInSGR {
            code += modifiers.rawValue << 2
            return Array("\u{1B}[<\(code);\(column + 1);\(row + 1)\(isRelease ? "m" : "M")".utf8)
        }
        // X10 has one byte for each number, and one code for every release.
        if isRelease { code = 3 }
        if modes.mouse != .presses { code += modifiers.rawValue << 2 }
        guard column < 223, row < 223 else { return nil }
        return Array("\u{1B}[M".utf8) + [code + 32, column + 33, row + 33].map(UInt8.init)
    }

    private func isWanted(by tracking: MouseTracking) -> Bool {
        switch (tracking, event) {
        case (.none, _): false
        case (.presses, .press(let button)): button.rawValue < 3
        case (.presses, _): false
        case (_, .press): true
        case (_, .release(let button)): button.rawValue < 3
        case (.drags, .move(let button)): button != nil
        case (.moves, .move): true
        case (.buttons, .move): false
        }
    }
}

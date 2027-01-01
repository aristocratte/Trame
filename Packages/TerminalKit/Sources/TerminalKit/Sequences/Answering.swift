// What a program asks the terminal. The answers hold numbers known here, never a text that came from the machine:
// whoever writes to the screen could otherwise type a command in the place of the person.
extension Screen {
    /// `CSI c`: a VT100 with bold and underline, what terminfo expects from `xterm-256color`.
    mutating func introduce() { answer("\u{1B}[?1;2c") }

    /// `CSI > c`: the first xterm that reports the mouse beyond column 223. Vim reads it to choose how to ask for the mouse.
    mutating func tellVersion() { answer("\u{1B}[>0;277;0c") }

    /// `CSI n`
    mutating func tellState(_ question: Int) {
        switch question {
        case 5: answer("\u{1B}[0n")
        case 6: tellPlace(prefix: "")
        default: break
        }
    }

    /// `CSI 6 n`: where the cursor is. `resize` learns the size of the screen that way on a serial line.
    mutating func tellPlace(prefix: String) {
        let row = page.cursor.row - (modes.usesOrigin ? page.margins.lowerBound : 0)
        answer("\u{1B}[\(prefix)\(row + 1);\(visibleColumn + 1)R")
    }
}

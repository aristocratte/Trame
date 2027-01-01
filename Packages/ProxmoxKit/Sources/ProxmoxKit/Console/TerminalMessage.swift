import Foundation

/// What the terminal of Proxmox takes: its orders are text, and say how long they are. What it gives back is the machine's own, with nothing around it.
enum TerminalMessage {
    /// Answered with `OK`.
    case greeting(ConsolePass)
    /// `0:5:hello`
    case typed(Data)
    /// `1:120:40:`
    case size(columns: Int, rows: Int)
    /// `2`
    case stillHere

    var bytes: Data {
        switch self {
        case .greeting(let pass): Data("\(pass.user):\(pass.ticket)\n".utf8)
        case .typed(let bytes): Data("0:\(bytes.count):".utf8) + bytes
        case .size(let columns, let rows): Data("1:\(columns):\(rows):".utf8)
        case .stillHere: Data("2".utf8)
        }
    }
}

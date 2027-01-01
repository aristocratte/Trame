extension String {
    /// Ready to be typed: a text from anywhere may hold a command, or the end of a paste followed by one.
    ///
    /// - Parameter brackets: the program asked to tell what is pasted from what is typed.
    func pasted(brackets: Bool) -> String {
        var typed = ""
        var previous: Unicode.Scalar = "\0"
        for scalar in unicodeScalars {
            switch scalar {
            case "\n": if previous != "\r" { typed.append("\r") }
            case "\t", "\r": typed.unicodeScalars.append(scalar)
            case _ where scalar.properties.generalCategory == .control: break
            default: typed.unicodeScalars.append(scalar)
            }
            previous = scalar
        }
        guard brackets, !typed.isEmpty else { return typed }
        return "\u{1B}[200~\(typed)\u{1B}[201~"
    }
}

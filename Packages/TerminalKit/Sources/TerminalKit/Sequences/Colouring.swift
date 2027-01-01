// `CSI m`: how the next letters look.
extension Screen {
    mutating func setPen(_ parameters: Parameters) {
        guard parameters.count > 0 else { return pen = Pen() }
        var index = 0
        while index < parameters.count {
            let number = parameters[index] ?? 0
            switch number {
            case 0: pen = Pen()
            case 1: pen.traits.insert(.bold)
            case 2: pen.traits.insert(.dim)
            case 3: pen.traits.insert(.italic)
            case 4: pen.underline = underline(parameters.isJoined(index + 1) ? parameters[index + 1] ?? 1 : 1)
            case 7: pen.traits.insert(.inverse)
            case 8: pen.traits.insert(.hidden)
            case 9: pen.traits.insert(.struck)
            case 21: pen.underline = .double
            case 22: pen.traits.subtract([.bold, .dim])
            case 23: pen.traits.remove(.italic)
            case 24: pen.underline = .none
            case 27: pen.traits.remove(.inverse)
            case 28: pen.traits.remove(.hidden)
            case 29: pen.traits.remove(.struck)
            case 30...37: pen.ink = .palette(UInt8(number - 30))
            case 38: if let ink = parameters.color(at: &index) { pen.ink = ink }
            case 39: pen.ink = .standard
            case 40...47: pen.ground = .palette(UInt8(number - 40))
            case 48: if let ink = parameters.color(at: &index) { pen.ground = ink }
            case 49: pen.ground = .standard
            // The colour of underlines is not drawn, but its numbers would be read as something else.
            case 58: _ = parameters.color(at: &index)
            case 90...97: pen.ink = .palette(UInt8(number - 90 + 8))
            case 100...107: pen.ground = .palette(UInt8(number - 100 + 8))
            default: break
            }
            index += 1
            while parameters.isJoined(index) { index += 1 }
        }
    }

    private func underline(_ number: Int) -> Underline {
        switch number {
        case 0: .none
        case 2: .double
        case 3: .curly
        case 4: .dotted
        case 5: .dashed
        default: .single
        }
    }
}

extension Parameters {
    /// Reads `38;5;n`, `38;2;r;g;b`, and the same with colons, where a number for the colour space may come first. Leaves the index on the last number read.
    fileprivate func color(at index: inout Int) -> Ink? {
        let start = index + 1
        guard let kind = self[start] else { return nil }
        if isJoined(start) {
            var end = start
            while isJoined(end + 1) { end += 1 }
            index = end
            if kind == 5, end >= start + 1 { return palette(start + 1) }
            if kind == 2, end >= start + 3 { return exact(end >= start + 4 ? start + 2 : start + 1) }
            return nil
        }
        switch kind {
        case 5:
            index = start + 1
            return palette(start + 1)
        case 2:
            index = start + 3
            return exact(start + 1)
        default:
            index = start
            return nil
        }
    }

    private func palette(_ index: Int) -> Ink? { UInt8(exactly: self[index] ?? 0).map(Ink.palette) }

    private func exact(_ index: Int) -> Ink? {
        guard let red = UInt8(exactly: self[index] ?? 0), let green = UInt8(exactly: self[index + 1] ?? 0), let blue = UInt8(exactly: self[index + 2] ?? 0) else { return nil }
        return .exact(RGB(red: red, green: green, blue: blue))
    }
}

import Testing
@testable import TerminalKit

struct ColouringTests {
    @Test(arguments: [
        ("1", Pen(traits: .bold)), ("2", Pen(traits: .dim)), ("3", Pen(traits: .italic)), ("7", Pen(traits: .inverse)), ("8", Pen(traits: .hidden)), ("9", Pen(traits: .struck)),
        ("4", Pen(underline: .single)), ("21", Pen(underline: .double)), ("4:3", Pen(underline: .curly)), ("4:0", Pen()), ("4:5;1", Pen(underline: .dashed, traits: .bold)),
        ("31", Pen(ink: .palette(1))), ("97", Pen(ink: .palette(15))), ("42", Pen(ground: .palette(2))), ("100", Pen(ground: .palette(8))),
        ("01;34", Pen(ink: .palette(4), traits: .bold)),
        ("38;5;208", Pen(ink: .palette(208))), ("48;5;17;1", Pen(ground: .palette(17), traits: .bold)),
        ("38;2;1;2;3", Pen(ink: .exact(RGB(red: 1, green: 2, blue: 3)))), ("48;2;1;2;3;4", Pen(ground: .exact(RGB(red: 1, green: 2, blue: 3)), underline: .single)),
        // With colons, with or without the number of a colour space.
        ("38:5:208", Pen(ink: .palette(208))), ("38:2:1:2:3", Pen(ink: .exact(RGB(red: 1, green: 2, blue: 3)))), ("38:2::1:2:3;1", Pen(ink: .exact(RGB(red: 1, green: 2, blue: 3)), traits: .bold)),
        // Colours that do not exist, and the colour of underlines, that is not drawn: neither turns into something else.
        ("38;5;256;1", Pen(traits: .bold)), ("38;2;300;1;1;1", Pen(traits: .bold)), ("38", Pen()), ("38;5", Pen(ink: .palette(0))), ("58;5;1;1", Pen(traits: .bold)), ("58:2::1:2:3;1", Pen(traits: .bold)),
        ("1;0", Pen()), ("1;", Pen()), ("", Pen()), ("5;6;10;73", Pen()),
    ])
    func `a pen as it was asked for`(numbers: String, pen: Pen) {
        #expect(Bench(3, 1, "\(csi)\(numbers)mx").pen(0, 0) == pen)
    }

    @Test(arguments: [("1", "22"), ("2", "22"), ("3", "23"), ("4", "24"), ("4:3", "24"), ("7", "27"), ("8", "28"), ("9", "29"), ("31", "39"), ("41", "49"), ("1;3;4;31", "")])
    func `what is put on can be taken off`(on: String, off: String) {
        #expect(Bench(3, 1, "\(csi)\(on)m\(csi)\(off)mx").pen(0, 0) == Pen())
    }
}

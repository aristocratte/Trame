import SwiftUI

/// What the firmware shows before the system starts.
struct FirmwarePicture: View {
    let isUEFI: Bool
    let isChosen: Bool

    var body: some View {
        SketchScreen(width: 100, height: 52, hasFoot: false, alignment: isUEFI ? .center : .topLeading) {
            if isUEFI {
                VStack(spacing: 8) {
                    Circle().strokeBorder(Sketch.strong, lineWidth: 3).frame(width: 16, height: 16)
                    SketchLine(width: 44).overlay(alignment: .leading) { SketchLine(width: 26, color: Sketch.touch(isChosen)) }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    SketchLine(width: 34, color: Sketch.strong)
                    SketchLine(width: 58)
                    SketchLine(width: 46)
                    SketchLine(width: 64)
                    RoundedRectangle(cornerRadius: 1).fill(Sketch.touch(isChosen)).frame(width: 5, height: 8)
                }
                .padding(8)
            }
        }
    }
}

/// A motherboard from above. The chipset sits under the processor, and the slots are what it brings: alike on one, long and short on the other.
struct ChipsetPicture: View {
    let family: Chipset.Family
    let isChosen: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, width in
                    RoundedRectangle(cornerRadius: 1).fill(Sketch.face).frame(width: width, height: 4)
                }
            }
            .frame(width: 56, alignment: .leading)
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Sketch.face)
                    .frame(width: 24, height: 24)
                    .overlay { RoundedRectangle(cornerRadius: 1.5).fill(Sketch.strong).frame(width: 10, height: 10) }
                RoundedRectangle(cornerRadius: 2).fill(Sketch.touch(isChosen)).frame(width: 12, height: 12)
            }
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in Capsule().fill(Sketch.face).frame(width: 3, height: 40) }
            }
        }
        .padding(10)
        .background(Sketch.body, in: .rect(cornerRadius: 6))
    }

    private var slots: [Double] {
        switch family {
        case .i440fx: [40, 40, 40, 40]
        case .q35: [56, 16, 56, 16]
        }
    }
}

import SwiftUI

/// What helps to read a bar: a stroke for each amount worth one, and figures as far as there is room.
struct BarScale: View {
    let marks: [BarLayout.Mark]
    let width: Double

    static let height = 20.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(marks) { mark in
                let isLast = mark.x > width - 1
                Rectangle()
                    .fill(Theme.track)
                    .frame(width: 1, height: mark.label == nil ? 3 : 5)
                    .offset(x: isLast ? width - 1 : mark.x)
                if let label = mark.label {
                    Text(label)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(mark.isEnd && !isLast ? Theme.ink : Theme.secondary)
                        .fixedSize()
                        .frame(width: 80, alignment: mark.x < 1 ? .leading : isLast ? .trailing : .center)
                        .offset(x: mark.x < 1 ? 0 : isLast ? width - 80 : mark.x - 40, y: 7)
                }
            }
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

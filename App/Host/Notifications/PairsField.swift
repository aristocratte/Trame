import SwiftUI

/// Names and their values, as many as it takes.
struct PairsField<Row: View>: View {
    let title: String
    let addition: String
    let count: Int
    let add: () -> Void
    let remove: (Int) -> Void
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        Field(title: title) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(0..<count, id: \.self) { index in
                    HStack(alignment: .top, spacing: 8) {
                        row(index)
                        IconButton(symbol: "minus", title: "Retirer") { withAnimation(Motion.layout) { remove(index) } }
                    }
                }
                Button { withAnimation(Motion.layout, add) } label: { Label(addition, systemImage: "plus") }.buttonStyle(.secondary)
            }
        }
    }
}

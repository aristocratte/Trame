import SwiftUI

/// For what cannot be undone: what is lost is said, and the name of the thing has to be typed.
struct TypedNameSheet: View {
    let title: String
    let symbol: String
    let loss: String
    let name: String
    let confirmation: String
    let perform: () -> Void

    @State private var typed = ""

    var body: some View {
        SheetFrame(title: title, symbol: symbol, confirmation: confirmation, isReady: typed == name, isDangerous: true, width: 480, confirm: perform) {
            Explanation(text: loss)
            Field(title: "Tapez \(name) pour confirmer") { TextEntry(title: "Nom", text: $typed) }
        }
    }
}

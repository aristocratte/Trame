import SwiftUI

/// How much a machine takes, in one large figure: typed over, or stepped.
struct StockFigure<Supply: Stock>: View {
    let title: String
    let stock: Supply
    @Binding var part: Supply.Part

    @State private var typing: Typing<Supply.Part>?

    var body: some View {
        let figure = stock.figure(of: part)
        HStack(spacing: 8) {
            FigureEntry(title: title, number: figure.number, unit: figure.unit, text: typed, isRefused: typing.still(part)?.isRefused == true, cancel: cancel)
            Spacer(minLength: 0)
            // At the edge, where they stay when the figure takes one more digit.
            StepButtons(title: title, value: stepped, step: 1, range: stock.reach(of: part))
        }
        .lineLimit(1)
    }

    private var typed: Binding<String?> {
        Binding { typing.still(part)?.text } set: { text in
            guard let text else { return typing = nil }
            var typing = typing.still(part) ?? Typing(text, over: part)
            typing.type(text, read: stock.read)
            // Together: drawn one after the other, they would not agree for a moment, and the field would close.
            withAnimation(Motion.state) { (self.typing, part) = (typing, typing.given) }
        }
    }

    private func cancel() {
        withAnimation(Motion.state) {
            if let origin = typing.still(part)?.origin { part = origin }
            typing = nil
        }
    }

    /// The buttons only say on which side: how far depends on the amount.
    private var stepped: Binding<Double> {
        Binding { stock.amount(of: part) } set: { wanted in
            withAnimation(Motion.state) { part = stock.step(part, wanted > stock.amount(of: part) ? .more : .less) }
        }
    }
}

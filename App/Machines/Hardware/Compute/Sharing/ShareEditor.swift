import ProxmoxKit
import SwiftUI

/// How much of its host a machine gets: the figure, and the bar it is taken from.
struct ShareEditor<Aside: View>: View {
    let entry: OptionEntry
    let supply: HostSupply
    /// Its name.
    let machine: String
    @Binding var part: HostPart
    /// What else there is to say about the figure, next to it.
    @ViewBuilder let aside: Aside

    @State private var typing: Typing<HostPart>?

    var body: some View {
        let typing = typing.still(part)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                let figure = supply.good.figure(part.amount)
                FigureEntry(title: entry.title, number: figure.number, unit: figure.unit, text: typed, isRefused: typing?.isRefused == true, cancel: cancel)
                StepButtons(title: entry.title, value: stepped, step: 1, range: part.reach(on: supply))
                ChangeMark(entry)
                aside
                Spacer(minLength: 12)
                if let left = supply.left(after: part.amount) {
                    Text(supply.good.balance(left, isNow: part.isNow))
                        .font(.label)
                        .monospacedDigit()
                        .foregroundStyle(left < 0 ? Theme.warning : Theme.ink)
                        .contentTransition(.numericText())
                }
            }
            .lineLimit(1)
            if supply.total != nil {
                ShareBar(supply: supply, machine: machine, part: $part)
            }
        }
        .found(as: entry)
    }

    private var typed: Binding<String?> {
        Binding { typing.still(part)?.text } set: { text in
            guard let text else { return typing = nil }
            var typing = typing.still(part) ?? Typing(text, over: part)
            typing.type(text) { text, origin in
                supply.good.read(text, insteadOf: origin.amount, on: supply.total).map { read in
                    var part = origin
                    part.give(read, on: supply)
                    return part
                }
            }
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

    /// The buttons only say on which side: the step depends on the amount.
    private var stepped: Binding<Double> {
        Binding { part.amount } set: { wanted in
            withAnimation(Motion.state) { part.step(wanted > part.amount ? .more : .less, on: supply) }
        }
    }
}

extension ShareEditor where Aside == EmptyView {
    init(entry: OptionEntry, supply: HostSupply, machine: String, part: Binding<HostPart>) {
        self.init(entry: entry, supply: supply, machine: machine, part: part) { EmptyView() }
    }
}

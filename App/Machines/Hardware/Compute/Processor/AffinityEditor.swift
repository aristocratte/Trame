import SwiftUI

/// The threads of the host a machine may run on: pressed one by one, swept over, or typed as Proxmox writes them.
struct AffinityEditor: View {
    let entry: OptionEntry
    /// How many the host has. `nil` when it does not answer.
    let threads: Int?
    @Binding var affinity: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OptionRow(entry) {
                AffinityEntry(title: entry.title, threads: threads, affinity: $affinity).frame(width: 172)
            }
            if let threads {
                ThreadMap(count: threads, chosen: Binding { ThreadSet(affinity) ?? ThreadSet() } set: { affinity = $0.text })
            }
        }
    }
}

/// The same, in Proxmox's words. What cannot be read, or does not exist on the host, is not taken.
private struct AffinityEntry: View {
    let title: String
    let threads: Int?
    @Binding var affinity: String
    @State private var typing: Typing<String>?
    @FocusState private var isFocused: Bool

    var body: some View {
        let text = typing.still(affinity)?.text ?? affinity
        CheckedEntry(title: title, text: Binding(get: { text }, set: type), prompt: "Tous les threads", check: ThreadSet.check(text, on: threads))
            .focused($isFocused)
            .onSubmit { if ThreadSet.check(text, on: threads).isAcceptable { typing = nil } }
            .onChange(of: isFocused) { if !isFocused { typing = nil } }
    }

    private func type(_ text: String) {
        var typing = typing.still(affinity) ?? Typing(affinity, over: affinity)
        typing.type(text) { text, _ in ThreadSet(typing: text, on: threads)?.text }
        withAnimation(Motion.state) { (self.typing, affinity) = (typing, typing.given) }
    }
}

/// One cell for each thread, in rows of one length.
private struct ThreadMap: View {
    let count: Int
    @Binding var chosen: ThreadSet
    @State private var width = 0.0
    /// What the sweep in progress does: it adds, or it takes away.
    @State private var isAdding: Bool?

    var body: some View {
        ThreadRows(count: count) {
            ForEach(0..<count, id: \.self) { thread in
                let isChosen = chosen.contains(thread)
                Text(String(thread))
                    .font(.label)
                    .monospacedDigit()
                    .foregroundStyle(isChosen ? Theme.onAccent : chosen.isEmpty ? Theme.ink : Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(isChosen ? Metric.processor.color : Theme.control, in: .rect(cornerRadius: Radius.control))
                    .accessibilityLabel("Thread \(thread)")
                    .accessibilityAddTraits(isChosen ? [.isToggle, .isSelected] : .isToggle)
                    .accessibilityAction { chosen.set(thread, to: !isChosen) }
            }
        }
        .contentShape(.rect)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    guard let thread = ThreadGrid(count: count, width: width).thread(at: drag.location) else { return }
                    let isAdding = isAdding ?? !chosen.contains(thread)
                    self.isAdding = isAdding
                    guard chosen.contains(thread) != isAdding else { return }
                    withAnimation(Motion.hover) { chosen.set(thread, to: isAdding) }
                }
                .onEnded { _ in isAdding = nil }
        )
    }
}

private struct ThreadRows: Layout {
    let count: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: ThreadGrid(count: count, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let grid = ThreadGrid(count: count, width: bounds.width)
        for (thread, cell) in subviews.enumerated() {
            let frame = grid.frame(of: thread)
            cell.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

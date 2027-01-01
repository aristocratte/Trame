import SwiftUI

/// What one sees first, as long as no server is known: the way in, and nothing around it that could be taken for a server.
struct ConnectionPage: View {
    let library: ServerLibrary
    @State private var flow: ConnectionFlow
    /// Of the card and what is under it.
    @State private var height = Self.usualHeight

    init(library: ServerLibrary) {
        self.library = library
        _flow = State(initialValue: library.firstConnection())
    }

    /// Before anything is said about what was typed.
    private static let usualHeight = 530.0
    private static let margin = 20.0

    /// In the middle. What is said later pushes down, so that the fields stay under the fingers, and only moves them up when there is no room left below.
    private func top(in space: Double) -> Double {
        max(Self.margin, min((space - Self.usualHeight) / 2, space - height - Self.margin))
    }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 14) {
                    ConnectionPanel(flow: flow, close: nil) { _ in }
                    if let date = library.copyDate {
                        Button("Voir la copie du \(date.formatted(.dateTime.day().month(.wide).locale(.french)))") { library.visitCopy() }
                            .buttonStyle(.quiet)
                    }
                }
                .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
                .frame(maxWidth: .infinity)
                .padding(.top, top(in: space.size.height))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
        }
        .background { Theme.window.gesture(WindowDragGesture()) }
    }
}

import SwiftUI

/// A page that could not be read: why, and another try.
struct FailedReading: View {
    let title: String
    let reason: String
    let retry: () async -> Void
    @State private var isTrying = false

    var body: some View {
        Block(title: title) {
            Explanation(text: reason)
        } actions: {
            Button("Réessayer") {
                isTrying = true
                Task {
                    await retry()
                    isTrying = false
                }
            }
            .buttonStyle(.secondary)
            .disabled(isTrying)
        }
    }
}

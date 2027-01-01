import Foundation

nonisolated extension Optional<String> {
    /// `8.4.21` is not at least `9.1`. Without a version, nothing new is offered.
    func isAtLeast(_ version: String) -> Bool {
        map { $0.compare(version, options: .numeric) != .orderedAscending } ?? false
    }
}

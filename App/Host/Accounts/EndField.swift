import SwiftUI

/// Until when somebody can enter.
struct EndField: View {
    @Binding var end: Date?

    private nonisolated enum Term: Hashable, Sendable { case never, month, quarter, year, date }
    @State private var term: Term

    init(end: Binding<Date?>) {
        _end = end
        _term = State(initialValue: end.wrappedValue == nil ? .never : .date)
    }

    var body: some View {
        Field(title: "Jusqu’à quand") {
            HStack(spacing: 8) {
                PickerField(title: "Jusqu’à quand", selection: Binding { term } set: { choose($0) }, choices: [
                    Choice(.never, "Toujours"), Choice(.month, "Un mois"), Choice(.quarter, "Trois mois"), Choice(.year, "Un an"), Choice(.date, "Une date"),
                ])
                if let date = end {
                    DatePicker("Date", selection: Binding { date } set: { (term, end) = (.date, $0) }, in: Date.now..., displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .environment(\.locale, .french)
                }
            }
        }
    }

    private func choose(_ term: Term) {
        self.term = term
        let months: Int? = switch term {
        case .never: nil
        case .month: 1
        case .quarter: 3
        case .year: 12
        case .date: 1
        }
        end = months.flatMap { Calendar.current.date(byAdding: .month, value: $0, to: .now) }
    }
}

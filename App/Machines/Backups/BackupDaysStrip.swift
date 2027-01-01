import SwiftUI

/// A stroke for each of the last days, as many as there is room for. Those with a backup are lit.
struct BackupDaysStrip: View {
    let backups: [Date]
    /// The stroke of today is where the next one would go.
    var pointsAtToday = false

    @State private var width = 0.0

    var body: some View {
        let days = BackupDays(count: StrokeStrip.count(in: width), backups: backups)
        VStack(alignment: .leading, spacing: 8) {
            StrokeStrip { day, count in
                days.kept.contains(day) ? Theme.good : pointsAtToday && day == count - 1 ? Theme.accent : Theme.track
            }
            // As tall as what is beside it.
            .frame(minHeight: 26, idealHeight: 26, maxHeight: 64)
            Color.clear
                .frame(height: 15)
                .overlay(alignment: .topLeading) {
                    ForEach(days.months, id: \.day) { month in
                        Text(month.title).offset(x: Double(month.day) * StrokeStrip.pitch)
                    }
                }
                .overlay(alignment: .topTrailing) { Text("auj.") }
                .font(.small)
                .foregroundStyle(Theme.secondary)
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement()
        .accessibilityLabel("\(days.kept.count) \(days.kept.count < 2 ? "jour sauvegardé" : "jours sauvegardés") sur les \(days.count) derniers")
    }
}

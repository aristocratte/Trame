import ProxmoxKit
import SwiftUI

/// How many backups of a machine stay, and what that comes to.
struct RetentionField: View {
    @Binding var retention: Retention
    /// Of the job that makes them. `nil` for backups made at any time.
    var schedule: String?
    /// Of what is backed up, and what there is to put it in.
    var weight: BackupWeight?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(Retention.Span.allCases, id: \.self) { span in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(span.unit(2)).font(.small).foregroundStyle(Theme.secondary)
                        NumberEntry(title: span.unit(2).capitalized, value: Binding<Int?> { retention[span] == 0 ? nil : retention[span] } set: { retention[span] = $0 ?? 0 }, range: 0...999, prompt: "0")
                    }
                }
            }
            let outlook = outlook
            Text(outlook.text).font(.small).monospacedDigit().foregroundStyle(outlook.isTight ? Theme.warning : Theme.secondary)
        }
    }

    private var outlook: (text: String, isTight: Bool) {
        if retention.keepsAll { return ("Aucune n’est jamais supprimée\u{00A0}: le stockage finira par se remplir", true) }
        guard let schedule, let year = retention.outlook(of: schedule, from: .now) else { return ("", false) }
        if let weight, !weight.fits(keeping: year.count) {
            return ("Il faudrait au moins \(Amount.text(weight.total(keeping: year.count))), et il y a \(Amount.text(weight.free)) libres", true)
        }
        let days = Calendar.current.dateComponents([.day], from: year.oldest, to: Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now).day ?? 0
        return ("Au bout d’un an\u{00A0}: \(year.count) par machine, la plus ancienne de \(days < 60 ? "\(max(1, days)) \(Retention.Span.daily.unit(max(1, days)))" : "\(days / 30) mois")", false)
    }
}

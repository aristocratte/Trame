import Foundation
import ProxmoxKit

nonisolated extension DiskReport {
    struct Line: Identifiable, Hashable {
        let id: Int
        let title: String
        let value: String
        let isKnown: Bool
        let isFailing: Bool
    }

    /// What matters first, then the rest.
    var lines: [Line] {
        let all = attributes.map { ($0.name, $0.raw, $0.isFailing) } + facts.map { ($0.name, $0.value, false) }
        let lines = all.enumerated().map { index, entry in
            let word = Word(of: entry.0)
            return Line(id: index, title: word.title, value: word.unit.text(entry.1), isKnown: word.matters, isFailing: entry.2)
        }
        return lines.filter { $0.isFailing || $0.isKnown } + lines.filter { !$0.isFailing && !$0.isKnown }
    }

    private struct Word {
        let title: String
        var unit = Unit.count
        var matters = true

        /// What an NVMe disk says is the same for all of them. A SATA disk may have words of its own, which are left as they are.
        init(of name: String) {
            self = if let known = Self.known[name.split(separator: " ").joined(separator: " ")] {
                known
            } else if let sensor = name.wholeMatch(of: /Temperature Sensor ([0-9]+)/) {
                Word("Capteur \(sensor.1)", .celsius, matters: false)
            } else {
                Word(name.replacing("_", with: " "), matters: false)
            }
        }

        private init(_ title: String, _ unit: Unit = .count, matters: Bool = true) { (self.title, self.unit, self.matters) = (title, unit, matters) }

        private static let known: [String: Word] = [
            "Power On Hours": Word("En marche", .hours), "Power_On_Hours": Word("En marche", .hours),
            "Temperature": Word("Température", .celsius), "Temperature_Celsius": Word("Température", .celsius), "Airflow_Temperature_Cel": Word("Température", .celsius),
            "Data Units Written": Word("Écrit en tout", .blocks(of: 512_000)), "Data Units Read": Word("Lu en tout", .blocks(of: 512_000)), "Total_LBAs_Written": Word("Écrit en tout", .blocks(of: 512)),
            "Percentage Used": Word("Usure"), "Wear_Leveling_Count": Word("Usure"), "Available Spare": Word("Réserve"), "Critical Warning": Word("Alerte", .alarm),
            "Power Cycles": Word("Mises sous tension"), "Power_Cycle_Count": Word("Mises sous tension"), "Unsafe Shutdowns": Word("Coupures brutales"),
            "Media and Data Integrity Errors": Word("Erreurs de données"), "Reported_Uncorrect": Word("Erreurs non corrigées"), "UDMA_CRC_Error_Count": Word("Erreurs de câble"),
            "Reallocated_Sector_Ct": Word("Secteurs remplacés"), "Current_Pending_Sector": Word("Secteurs en attente"), "Offline_Uncorrectable": Word("Secteurs perdus"),

            "Available Spare Threshold": Word("Réserve minimale", matters: false), "Error Information Log Entries": Word("Erreurs notées", matters: false),
            "Host Read Commands": Word("Lectures", matters: false), "Host Write Commands": Word("Écritures", matters: false),
            "Controller Busy Time": Word("Temps d’activité", .minutes, matters: false), "Warning Comp. Temperature Time": Word("Temps passé trop chaud", .minutes, matters: false),
            "Critical Comp. Temperature Time": Word("Temps en surchauffe", .minutes, matters: false),
        ]
    }

    private enum Unit {
        case count, hours, minutes, celsius, alarm
        /// In bytes.
        case blocks(of: Int64)

        /// smartctl counts the American way: `14,384`, `100%`, `26 Celsius`, `14,930,911 [7.64 TB]`, `31 (Min/Max 20/45)`, `21336h+08m+03.500s`.
        func text(_ raw: String) -> String {
            if case .alarm = self { return raw == "0x00" ? "Aucune" : raw }
            guard let digits = raw.prefixMatch(of: /[0-9][0-9,]*/), let value = Int64(digits.0.replacing(",", with: "")) else { return raw }
            let number = value.formatted(.number.locale(.french))
            return switch self {
            case .hours: "\(number)\u{00A0}h"
            case .minutes: "\(number)\u{00A0}min"
            case .celsius: "\(number)\u{00A0}°C"
            case .blocks(let size): Amount.text(value.multipliedReportingOverflow(by: size).partialValue)
            case .count, .alarm:
                switch raw[digits.range.upperBound...] {
                case "": number
                case "%": "\(number)\u{00A0}%"
                default: raw
                }
            }
        }
    }
}

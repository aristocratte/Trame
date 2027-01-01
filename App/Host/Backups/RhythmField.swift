import ProxmoxKit
import SwiftUI

/// When something comes round, chosen like an alarm. What an alarm cannot say is written as Proxmox writes it.
struct RhythmField: View {
    @Binding var schedule: String
    /// The next times, as the server reckons them.
    let dates: [Date]
    let flaw: String?

    private nonisolated enum Shape: Hashable { case week, month, free }

    @State private var isFree = false

    var body: some View {
        let rhythm = isFree ? nil : Rhythm(schedule)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Segments(choices: [Choice(Shape.week, "Semaine"), Choice(.month, "Mois"), Choice(.free, "Autre")], selection: Binding { shape(of: rhythm) } set: { change(to: $0) })
                Spacer(minLength: 0)
                if let rhythm { TimeEntry(time: Binding { rhythm.time } set: { var new = rhythm; new.time = $0; schedule = new.schedule }) }
            }
            switch rhythm?.days {
            case .week(let days):
                HStack(spacing: 6) {
                    ForEach(Weekday.allCases, id: \.self) { day in
                        DayButton(title: String(day.name.prefix(3)), isOn: days.contains(day)) { edit { $0.toggle(day) } }
                    }
                }
            case .month(let days):
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 11), spacing: 6) {
                    ForEach(1...31, id: \.self) { day in DayButton(title: String(day), isOn: days.contains(day)) { edit { $0.toggle(dayOfTheMonth: day) } } }
                }
            case nil:
                CheckedEntry(title: "Horaire", text: $schedule, prompt: "mon..fri 02:30", fault: flaw)
            }
            if !dates.isEmpty {
                Text("Prochaines\u{00A0}: \(dates.map(\.dayAndTime).joined(separator: ", "))")
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private func shape(of rhythm: Rhythm?) -> Shape {
        switch rhythm?.days {
        case .week: .week
        case .month: .month
        case nil: .free
        }
    }

    private func change(to shape: Shape) {
        let time = Rhythm(schedule)?.time ?? Rhythm("02:30")?.time
        withAnimation(Motion.layout) {
            isFree = shape == .free
            guard let time else { return }
            if shape == .week { schedule = Rhythm.everyDay(at: time).schedule } else if shape == .month { schedule = Rhythm.firstOfTheMonth(at: time).schedule }
        }
    }

    private func edit(_ change: (inout Rhythm) -> Void) {
        guard var rhythm = Rhythm(schedule) else { return }
        change(&rhythm)
        withAnimation(Motion.state) { schedule = rhythm.schedule }
    }
}

private struct DayButton: View {
    let title: String
    let isOn: Bool
    let toggle: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            Text(title)
                .font(.label)
                .monospacedDigit()
                .foregroundStyle(isOn ? Theme.onAccent : Theme.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(isOn ? Theme.accent : isHovered ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.control))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// `02:30`, typed or stepped by a quarter of an hour.
struct TimeEntry: View {
    @Binding var time: Rhythm.Time
    @State private var typed: String?

    var body: some View {
        HStack(spacing: 8) {
            Text("à").font(.text).foregroundStyle(Theme.secondary)
            TextEntry(title: "Heure", text: Binding { typed ?? time.text } set: { type($0) }, isRefused: typed.map { Self.read($0) == nil } ?? false)
                .frame(width: 66)
                .onSubmit { typed = nil }
            StepButtons(title: "Heure", value: Binding { Double(time.hour * 60 + time.minute) } set: { step(to: Int($0)) }, step: 15, range: -15...1455)
        }
    }

    private func type(_ text: String) {
        typed = text
        if let read = Self.read(text) { time = read }
    }

    private func step(to minutes: Int) {
        typed = nil
        time = time.adding(minutes: minutes - time.hour * 60 - time.minute)
    }

    /// `2:30`, `02h30`, `0230`
    static func read(_ text: String) -> Rhythm.Time? {
        guard let match = text.wholeMatch(of: /\s*([0-9]{1,2})\s*[:hH]?\s*([0-9]{2})?\s*/), let hour = Int(match.1) else { return nil }
        return Rhythm.Time(hour: hour, minute: match.2.flatMap { Int($0) } ?? 0)
    }
}

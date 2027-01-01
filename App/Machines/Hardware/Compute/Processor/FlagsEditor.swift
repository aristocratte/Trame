import SwiftUI

/// The flags a machine forces on its processor, whatever its type says. Most have none.
struct FlagsEditor: View {
    let entry: OptionEntry
    @Binding var list: [String]
    /// The model of its processor.
    let host: String?
    let version: String?

    private static let states = [Choice(true, "Activé"), Choice(false, "Désactivé")]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            OptionRow(entry) { menu }
            ForEach(ForcedFlags(list).flags) { flag in
                HStack(spacing: 10) {
                    Text(flag.known?.title ?? flag.name)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                    if flag.known != nil {
                        Text(flag.name)
                            .font(.text)
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 12)
                    Segments(choices: Self.states, selection: Binding { flag.isOn } set: { force(flag.name, $0) })
                    IconButton(symbol: "xmark", title: "Ne plus forcer", isFilled: false) {
                        withAnimation(Motion.layout) { force(flag.name, nil) }
                    }
                }
                .lineLimit(1)
                .frame(minHeight: 40)
                // Under the title of the option it belongs to.
                .padding(.leading, 42)
                .help(flag.known?.explanation ?? "")
                .transition(.opacity)
            }
        }
    }

    private var menu: some View {
        let groups = ForcedFlags(list).others(for: host, version: version)
        return AddMenu {
            ForEach(groups, id: \.group) { group in
                Section(group.group.title) {
                    ForEach(group.flags) { flag in
                        Button("\(flag.title) (\(flag.rawValue))") {
                            withAnimation(Motion.layout) { force(flag.rawValue, true) }
                        }
                    }
                }
            }
        }
        .disabled(groups.isEmpty)
        .accessibilityLabel("Ajouter un drapeau")
    }

    private func force(_ name: String, _ isOn: Bool?) {
        var flags = ForcedFlags(list)
        flags[name] = isOn
        list = flags.list
    }
}

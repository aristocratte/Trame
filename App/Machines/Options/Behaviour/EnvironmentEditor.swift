import ProxmoxKit
import SwiftUI

/// Variables given to the first program of a container: `LANG=fr_FR.UTF-8`.
struct EnvironmentEditor: View {
    let file: MachineFile

    private static let variables = OptionEntry(.environment, "Variables d’environnement", "list.bullet.rectangle", keywords: "env environment variable oci")

    static let entries = [variables]

    /// Every line has to be right before any is written.
    @State private var draft: String?
    /// Nobody likes to be told off in the middle of a word.
    @State private var hasWaited = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OptionCaption(Self.variables)
            ParagraphEntry(
                title: Self.variables.title, text: Binding { draft ?? file[.environment].joined(separator: "\n") } set: { type($0) }, prompt: "LANG=fr_FR.UTF-8",
                lines: 2...8
            )
            if hasWaited, let draft, Self.read(draft) == nil {
                Text("Une variable par ligne, sous la forme NOM=valeur").font(.small).foregroundStyle(Theme.danger).transition(.opacity)
            }
        }
        .animation(Motion.state, value: hasWaited)
        .task(id: draft) {
            hasWaited = false
            if (try? await Task.sleep(for: .seconds(0.7))) != nil { hasWaited = true }
        }
        .found(as: Self.variables)
        .onChange(of: file[.environment]) { _, new in
            // Not from here.
            if let draft, new != Self.read(draft) ?? file.kept[.environment] { self.draft = nil }
        }
        .onDrop(ofChangesIn: file) { draft = nil }
    }

    private func type(_ typed: String) {
        draft = typed
        file[.environment] = Self.read(typed) ?? file.kept[.environment]
    }

    private static func read(_ typed: String) -> [String]? {
        let lines = typed.split(whereSeparator: \.isNewline).map(String.init)
        return lines.allSatisfy { $0.wholeMatch(of: /[A-Za-z0-9_]+=.*/) != nil } ? lines : nil
    }
}

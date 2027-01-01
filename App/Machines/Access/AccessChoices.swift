import ProxmoxKit
import SwiftUI

/// Everybody a role can be given to.
struct HolderChoice: View {
    let holders: [AccessHolder]
    let choose: (AccessHolder) -> Void
    @State private var query = ""

    var body: some View {
        if holders.isEmpty {
            EmptyLine(symbol: "person.badge.plus", text: "Personne d’autre n’a de compte sur ce serveur")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if holders.count > 8 { TextEntry(title: "Rechercher", text: $query, prompt: "Rechercher") }
                group("Personnes") { if case .user = $0 { true } else { false } }
                group("Groupes") { if case .group = $0 { true } else { false } }
                group("Jetons d’API") { if case .token = $0 { true } else { false } }
            }
        }
    }

    private var found: [AccessHolder] {
        query.isEmpty ? holders : holders.filter { $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    @ViewBuilder private func group(_ title: String, _ belongs: (AccessHolder) -> Bool) -> some View {
        let members = found.filter(belongs)
        if !members.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.label).foregroundStyle(Theme.secondary)
                VStack(spacing: 0) {
                    ForEach(members, id: \.self) { holder in HolderLine(holder: holder) { choose(holder) } }
                }
            }
        }
    }
}

private struct HolderLine: View {
    let holder: AccessHolder
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                HolderTile(holder: holder)
                VStack(alignment: .leading, spacing: 1) {
                    Text(holder.title).font(.label).foregroundStyle(Theme.ink)
                    Text(holder.detail).font(.small).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isHovered ? Theme.ink : Theme.muted)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 50)
            .background(isHovered ? Theme.control : .clear, in: .rect(cornerRadius: Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
        .help(holder.name)
    }
}

/// The roles by what they allow, from the least to the most.
struct RoleChoice: View {
    let roles: [AccessRole]
    /// Given already: once is enough.
    var taken: Set<String> = []
    var place = AccessPlace.machine(0)
    @Binding var selection: String?
    @State private var showsOthers = false

    var body: some View {
        let offered = roles.useful(at: place)
        let others = offered.others.filter { !taken.contains($0.name) }
        // One that is chosen is always in sight.
        let areOthersShown = showsOthers || others.contains { $0.name == selection }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(offered.main.filter { !taken.contains($0.name) }) { line(for: $0) }
            if !others.isEmpty, !areOthersShown {
                Button(place.areas.count == 1 ? "Autres rôles, équivalents ici" : "Autres rôles") { withAnimation(Motion.layout) { showsOthers = true } }
                    .buttonStyle(.quiet)
                    .padding(.leading, -12)
            }
            if areOthersShown { ForEach(others) { line(for: $0) } }
        }
    }

    private func line(for role: AccessRole) -> some View {
        RoleLine(name: role.name, meaning: RoleMeaning(role, among: roles, at: place), isSelected: role.name == selection) { selection = role.name }
    }
}

private struct RoleLine: View {
    let name: String
    let meaning: RoleMeaning
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 14) {
                PowerGauge(share: meaning.share)
                VStack(alignment: .leading, spacing: 2) {
                    Text(meaning.title).font(.label).foregroundStyle(Theme.ink)
                    // All of it: this is what is being decided.
                    Text(meaning.detail).font(.small).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Text(name).font(.small).foregroundStyle(Theme.secondary).fixedSize()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(minHeight: 54)
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.tile))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

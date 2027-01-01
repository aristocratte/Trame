import ProxmoxKit
import SwiftUI

/// Where the server is, who is asking. All that it takes, at once.
struct ConnectionForm: View {
    @Bindable var flow: ConnectionFlow
    @FocusState.Binding var focus: ConnectionFlow.Entry?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                heading("Serveur").frame(height: 20)
                server
                addressRemark
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    heading(flow.way == .password ? "Compte" : "Jeton")
                    Spacer()
                    Segments(choices: [Choice(.password, "Mot de passe"), Choice(.token, "Jeton d’API")], selection: $flow.way)
                }
                account
                if let remark = flow.progress.accountRemark { Explanation(text: remark).padding(.top, 2) }
            }
            .disabled(flow.progress == .working)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.label).foregroundStyle(Theme.secondary)
    }

    private var server: some View {
        WideEntry(
            title: "Adresse du serveur", symbol: "network", text: $flow.address, prompt: "192.168.1.10 ou pve.maison.lan", isRefused: isRefused(.address)
        ) {
            // Another port shows in what is typed.
            if ((try? ServerAddress(parsing: flow.address))?.port ?? ServerAddress.defaultPort) == ServerAddress.defaultPort {
                Text("port \(String(ServerAddress.defaultPort))").font(.small).foregroundStyle(Theme.secondary)
            }
        }
        .focused($focus, equals: .address)
        .disabled(flow.progress == .working)
    }

    @ViewBuilder private var addressRemark: some View {
        switch flow.progress {
        case .refused(.address, let reason), .stranger(let reason): Explanation(text: reason).padding(.top, 2)
        case .silent(let address, let reason):
            Explanation(text: reason).padding(.top, 2)
            NoAnswerNotice(address: address)
        case .heldBack: LocalNetworkNotice()
        case .known(let server, let elsewhere): KnownNotice(server: server, isCertain: elsewhere == nil)
        default: EmptyView()
        }
    }

    @ViewBuilder private var account: some View {
        switch flow.way {
        case .password:
            WideEntry(title: "Nom du compte", symbol: "person", text: $flow.user, prompt: "root", isRefused: isRefused(.user)) {
                RealmMenu(realms: flow.realms, selection: $flow.realm)
            }
            .focused($focus, equals: .user)
            WideEntry(title: "Mot de passe", symbol: "key", text: $flow.password.text, prompt: "Mot de passe", isSecret: true, isRefused: isRefused(.password))
                .focused($focus, equals: .password)
                .help("Il sert à créer le jeton de ce Mac, puis il est oublié.")
        case .token:
            WideEntry(
                title: "Identifiant du jeton", symbol: "person.text.rectangle", text: $flow.tokenID, prompt: "root@pam!maison", isRefused: isRefused(.tokenID)
            )
            .focused($focus, equals: .tokenID)
            // A whole token was pasted here. Until the focus leaves, the field goes on showing all of it.
            .onChange(of: flow.tokenSecret) { if focus == .tokenID { focus = .tokenSecret } }
            WideEntry(title: "Secret du jeton", symbol: "key", text: $flow.tokenSecret.text, prompt: "Secret", isSecret: true, isRefused: isRefused(.tokenSecret))
                .focused($focus, equals: .tokenSecret)
        }
    }

    private func isRefused(_ entry: ConnectionFlow.Entry) -> Bool {
        if case .refused(entry, _) = flow.progress { true } else { false }
    }
}

private extension ConnectionFlow.Progress {
    /// What is said under the account: about it, or about nothing in particular.
    var accountRemark: String? {
        switch self {
        case .refused(let entry, let reason): entry == .address ? nil : reason
        case .failed(let reason): reason
        default: nil
        }
    }
}

/// Where the account is kept. Proxmox calls it a realm.
private struct RealmMenu: View {
    let realms: [Realm]
    @Binding var selection: Realm.ID
    @State private var isHovered = false

    var body: some View {
        Menu {
            Picker("Royaume", selection: $selection) {
                ForEach(realms) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(realms.first { $0.id == selection }?.name ?? selection).font(.label)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(isHovered ? Theme.ink : Theme.secondary)
            .lineLimit(1)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .help("Royaume (realm)\u{00A0}: là où le compte est tenu.")
        .accessibilityLabel("Royaume")
    }
}

/// The server of the list that is there already.
private struct KnownNotice: View {
    let server: SavedServer
    let isCertain: Bool

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "server.rack", tint: Theme.good)
            VStack(alignment: .leading, spacing: 1) {
                Text(isCertain ? "\(server.name) est déjà dans Trame" : "C’est sans doute \(server.name)")
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                Text(isCertain ? server.address.displayName : "Même certificat à \(server.address.displayName)")
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
    }
}

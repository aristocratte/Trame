import ProxmoxKit
import SwiftUI

/// What cloud-init sets up inside a virtual machine when it starts: who may enter, and how it is reached.
struct CloudInitBlock: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let snippets: [Volume.ID]

    private static let user = OptionEntry(.cloudInitUser, "Utilisateur", "person", keywords: "cloud-init ciuser user compte")
    private static let password = OptionEntry(.cloudInitPassword, "Mot de passe", "ellipsis.rectangle", keywords: "cloud-init cipassword password")
    private static let keys = OptionEntry(.cloudInitKeys, "Clés SSH", "key.horizontal", keywords: "cloud-init sshkeys clé publique ssh key")
    private static let upgrade = OptionEntry(.upgradesAtFirstBoot, "Mettre à jour au premier démarrage", "arrow.down.circle", keywords: "cloud-init ciupgrade upgrade packages paquets")
    private static let format = OptionEntry(.cloudInitFormat, "Format", "opticaldisc", keywords: "cloud-init citype nocloud configdrive2 opennebula")
    private static let files = OptionEntry(.cloudInitFiles, "Fichiers personnalisés", "doc.text", keywords: "cloud-init cicustom snippets user network meta vendor yaml")

    private static func address(_ version: IPVersion, of slot: String) -> OptionEntry {
        OptionEntry(
            version.address(of: slot, in: .virtualMachine), version == .four ? "Adresse IPv4" : "Adresse IPv6", "network", keywords: "cloud-init ipconfig ip dhcp fixe statique passerelle gateway slaac"
        )
    }

    private static let accountEntries = [user, password, keys, upgrade]
    private static let networkEntries = [address(.four, of: "net0"), address(.six, of: "net0")] + NameServiceRows.entries

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .virtualMachine ? accountEntries + networkEntries + [format, files] : []
    }

    var body: some View {
        if file.configuration.disks.contains(where: \.isCloudInit) {
            Block(title: "Cloud-init") {
                settings
            } actions: {
                TitleMark(Self.files)
                // There is no image yet for a machine that is still to be made.
                if !file.isPlan { CloudInitRefresh(session: session, machine: machine, file: file) }
            }
        } else {
            Block(title: "Cloud-init") {
                EmptyView()
            } actions: {
                MissingCloudInitDrive(storages: session.snapshot?.diskStorages(for: machine).map(\.name) ?? [], file: file)
            }
            .standsIn(for: Self.entries(for: machine.kind))
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(CloudInitPart.allCases.filter { !file[$0].isEmpty }, id: \.self) { CustomFileRow(part: $0, file: file) }
                .standsIn(for: replaced)
            if file[.user].isEmpty { account }
            if file[.network].isEmpty { network }
            AdvancedFold(entries: [Self.format, Self.files], used: file[.cloudInitFormat].isEmpty ? [] : [Self.format]) {
                OptionGrid {
                    ForEach(CloudInitPart.allCases, id: \.self) { part in
                        SnippetRow(OptionEntry(.cloudInitFiles, part.title, "doc.text"), selection: chosenFile(for: part), among: snippets)
                            .help("Un extrait de l’hôte qui \(part.effect).")
                    }
                    PickerRow(Self.format, selection: file.binding(.cloudInitFormat), choices: [
                        Choice("", "Selon le système"), Choice("nocloud", "NoCloud"), Choice("configdrive2", "ConfigDrive 2"), Choice("opennebula", "OpenNebula"),
                    ])
                }
            }
        }
    }

    private var replaced: [OptionEntry] {
        (file[.user].isEmpty ? [] : Self.accountEntries) + (file[.network].isEmpty ? [] : Self.networkEntries)
    }

    private var account: some View {
        Halves {
            VStack(spacing: 2) {
                OptionRow(Self.user) {
                    TextEntry(title: Self.user.title, text: file.binding(.cloudInitUser), prompt: "Celui de l’image").frame(width: 172)
                }
                KeyList(entry: Self.keys, keys: file.binding(.cloudInitKeys))
                    // One that is half typed goes when everything is put back.
                    .id(file.discards)
            }
            VStack(spacing: 2) {
                OptionRow(Self.password) {
                    // Holds stars when there is one. Typing starts a new one.
                    TextEntry(title: Self.password.title, text: file.binding(.cloudInitPassword), prompt: "Aucun", isSecret: true).frame(width: 172)
                }
                SwitchRow(Self.upgrade, isOn: file.binding(.upgradesAtFirstBoot))
            }
        }
    }

    private var network: some View {
        VStack(alignment: .leading, spacing: 2) {
            // For the machine as a whole, so ahead of the first card.
            OptionGrid { NameServiceRows(file: file) }
            ForEach(file.configuration.networkCards(in: .virtualMachine)) { card in
                HStack(spacing: 8) {
                    Text("Carte \(card.id)").font(.label)
                    Text(card.bridge ?? "Débranchée").font(.text)
                    // Its rows only speak for the address: the gateway may be all that changed.
                    ChangeMark(option: IPVersion.four.address(of: card.id, in: .virtualMachine).option)
                }
                .foregroundStyle(Theme.secondary)
                .padding(.top, 12)
                .padding(.bottom, 2)
                Halves(minimum: 420, gap: 2) {
                    CardAddressRow(entry: Self.address(.four, of: card.id), version: .four, slot: card.id, kind: .virtualMachine, file: file, neighbour: address(of: card.bridge))
                    CardAddressRow(entry: Self.address(.six, of: card.id), version: .six, slot: card.id, kind: .virtualMachine, file: file)
                }
            }
        }
    }

    private func address(of bridge: String?) -> String? {
        session.offers[machine.node]?.bridges.first { $0.name == bridge }?.address
    }

    private func chosenFile(for part: CloudInitPart) -> Binding<String> {
        Binding { file[part] } set: { volume in withAnimation(Motion.layout) { file[part] = volume } }
    }
}

/// A file of the host in the place of settings of this page.
private struct CustomFileRow: View {
    let part: CloudInitPart
    let file: MachineFile

    var body: some View {
        let name = SnippetName(file[part])
        ListRow(symbol: "doc.text", title: name.file, detail: "Sur \(name.storage), \(part.effect)") {
            Button("Retirer") { withAnimation(Motion.layout) { file[part] = "" } }
                .buttonStyle(.secondary)
                .help("Revenir à ce que Proxmox écrit lui-même")
        }
    }
}

/// Offers the drive cloud-init needs.
private struct MissingCloudInitDrive: View {
    let storages: [String]
    let file: MachineFile
    @State private var storage: String?

    var body: some View {
        if let leaving = file.leaving(where: \.isCloudInit) {
            Button("Garder le lecteur") { withAnimation(Motion.layout) { file.keep(leaving) } }
                .buttonStyle(.secondary)
                .help("Il est encore là jusqu’au prochain démarrage, et ne peut pas être refait à côté.")
        } else if let first = storages.first, let slot = freeSlot {
            let choice = Binding { storage ?? first } set: { storage = $0 }
            PickerField(title: "Stockage du lecteur", selection: choice, choices: storages.map { Choice($0, $0) }).frame(width: 124)
            Button("Ajouter le lecteur") {
                withAnimation(Motion.layout) { file[slot] = "\(choice.wrappedValue):cloudinit" }
            }
            .buttonStyle(.secondary)
        }
    }

    /// Where Proxmox itself would put it, then wherever there is room.
    private var freeSlot: String? {
        let configuration = file.configuration
        return configuration["ide2"] == nil ? "ide2" : configuration.freeSlot(of: "ide", below: 4) ?? configuration.freeSlot(of: "sata", below: 6)
    }
}

/// Writes the drive again, so that the machine finds its new settings at the next start.
private struct CloudInitRefresh: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    private enum Phase: Equatable {
        case ready, working, done
        case failed(String)
    }

    @State private var phase = Phase.ready

    var body: some View {
        if case .failed(let reason) = phase {
            Text(reason).font(.text).foregroundStyle(Theme.danger).lineLimit(1).truncationMode(.tail).help(reason)
        }
        Button {
            Task { await refresh() }
        } label: {
            Label(phase == .done ? "Image régénérée" : "Régénérer l’image", systemImage: phase == .done ? "checkmark" : "arrow.triangle.2.circlepath")
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.secondary)
        // Only what the server knows goes into the image.
        .disabled(phase == .working || !file.edited.isEmpty)
        .help(file.edited.isEmpty ? "Réécrire le lecteur cloud-init avec les réglages actuels" : "Les modifications sont à appliquer d’abord")
        .animation(Motion.state, value: phase)
        .task(id: phase) {
            // Interrupted, it starts again: only time takes the news away.
            guard phase == .done, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            phase = .ready
        }
    }

    private func refresh() async {
        phase = .working
        do {
            try await session.link.regenerateCloudInit(of: machine)
            phase = .done
            await file.load(machine, from: session)
        } catch {
            phase = .failed(error.explanation)
        }
    }
}

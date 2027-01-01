import ProxmoxKit
import SwiftUI

/// A machine to be made of a backup, as it is being filled in.
nonisolated struct NewMachineDraft {
    /// As it is typed. Empty: the one in the backup.
    var name = ""
    /// As it is typed.
    var number = ""
    /// The original is still on the network with its own.
    var hasNewAddresses = true
    var startsAfter = false

    func check(beside others: [Machine]) -> TypingCheck {
        number.isEmpty ? .empty : TypingCheck(flaw: Machine.numberFlaw(in: number, beside: others))
    }

    var nameCheck: TypingCheck { name.isEmpty ? .empty : TypingCheck(flaw: Machine.nameFlaw(in: name)) }

    /// `nil` as long as Proxmox would say no.
    func target(beside others: [Machine]) -> RestoreTarget? {
        guard check(beside: others) == .valid, nameCheck.isAcceptable, let id = Int(number) else { return nil }
        return .newMachine(id, keepsAddresses: !hasNewAddresses)
    }
}

/// What a machine made of a backup does not take from the original.
struct NewMachineForm: View {
    @Binding var draft: NewMachineDraft
    /// Those that already have a number.
    let others: [Machine]
    /// The settings of the original.
    let configuration: Configuration?
    let kind: Machine.Kind

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Field(title: "Nom") {
                CheckedEntry(title: "Nom", text: $draft.name, prompt: configuration?[.name(of: kind)] ?? "", check: draft.nameCheck)
            }
            Field(title: "Numéro") {
                CheckedEntry(title: "Numéro", text: $draft.number, check: draft.check(beside: others))
            }
            .frame(width: 164)
        }
        VStack(spacing: 0) {
            AnswerRow(title: "Nouvelles adresses MAC", symbol: "network") {
                Switch(title: "Nouvelles adresses MAC", isOn: $draft.hasNewAddresses)
            }
            .help("Avec les mêmes, les deux machines ne peuvent pas être allumées ensemble sur le réseau (unique)")
            if let addresses = configuration?.fixedAddresses(in: kind), !addresses.isEmpty {
                AnswerRow(title: "Garde l’adresse IP \(addresses.joined(separator: ", "))", symbol: "exclamationmark.triangle", tint: Theme.warning) {
                    Text("À changer avant de la démarrer").font(.text).foregroundStyle(Theme.secondary)
                }
            }
            AnswerRow(title: "Démarrer ensuite", symbol: "play") { Switch(title: "Démarrer ensuite", isOn: $draft.startsAfter) }
        }
    }
}

nonisolated extension Configuration {
    /// The IP addresses written in the settings, which a copy of the machine has too: Proxmox only makes new hardware ones.
    func fixedAddresses(in kind: Machine.Kind) -> [String] {
        networkCards(in: kind).compactMap(\.assignedAddress).filter { $0 != "dhcp" }.map { String($0.prefix { $0 != "/" }) }
    }
}

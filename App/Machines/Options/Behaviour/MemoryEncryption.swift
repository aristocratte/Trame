import ProxmoxKit
import SwiftUI

/// Hides the memory of the machine from its own host, on the processors that can.
struct MemoryEncryption: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    private static let encryption = OptionEntry(.memoryEncryption, "RAM chiffrée", "memorychip", keywords: "mémoire chiffrement encryption amd-sev sev sev-es sev-snp intel-tdx tdx confidential")
    private static let debugging = OptionEntry(.allowsMemoryDebugging, "Débogage par l’hôte", "ladybug", keywords: "amd-sev no-debug")
    private static let sharing = OptionEntry(.allowsMemoryKeySharing, "Partage de la clé", "key", keywords: "amd-sev no-key-sharing")
    private static let threads = OptionEntry(.allowsSharedCores, "Hôte avec SMT", "arrow.triangle.branch", keywords: "amd-sev allow-smt hyperthreading")
    private static let kernel = OptionEntry(.measuresKernel, "Empreinte du noyau", "number.square", keywords: "amd-sev kernel-hashes")
    private static let proof = OptionEntry(.provesEncryption, "Attestation", "checkmark.seal", keywords: "intel-tdx attestation")
    private static let service = OptionEntry(.proofServiceID, "Service d’attestation", "point.topleft.down.to.point.bottomright.curvepath", keywords: "intel-tdx vsock-cid qgs")
    private static let port = OptionEntry(.proofServicePort, "Port d’attestation", "number", keywords: "intel-tdx vsock-port qgs")

    static let entries = [encryption]

    /// Each brand has its option. The row carries the mark of the one that moves.
    private var entry: OptionEntry {
        let intel = OptionEntry(.intelMemoryEncryption, Self.encryption.title, Self.encryption.symbol)
        return file.edited.contains(intel.option) || file.waiting.contains(intel.option) ? intel : Self.encryption
    }

    var body: some View {
        if choices.count > 1 {
            PickerRow(entry, selection: choice, choices: choices).help("L’hôte lui-même ne peut plus lire la mémoire de la machine.")
        } else {
            OptionRow(entry) { Text("Pas avec ce processeur").font(.text).foregroundStyle(Theme.secondary) }
                .help("Demande un AMD EPYC, ou un Xeon récent avec Proxmox VE 9.1.")
        }
        let amd = file[.memoryEncryption]
        if !amd.isEmpty {
            SwitchRow(Self.debugging, isOn: file.binding(.allowsMemoryDebugging))
            if amd == "snp" {
                SwitchRow(Self.threads, isOn: file.binding(.allowsSharedCores))
            } else {
                SwitchRow(Self.sharing, isOn: file.binding(.allowsMemoryKeySharing))
            }
            SwitchRow(Self.kernel, isOn: file.binding(.measuresKernel))
        }
        if !file[.intelMemoryEncryption].isEmpty {
            SwitchRow(Self.proof, isOn: file.binding(.provesEncryption)).help("La machine peut prouver à quelqu’un d’autre qu’elle est bien chiffrée.")
            if file[.provesEncryption] {
                NumberRow(Self.service, value: number(.proofServiceID), range: 2...Int(UInt32.max), prompt: "2").help("Vsock CID : 2 est l’hôte.")
                NumberRow(Self.port, value: number(.proofServicePort), range: 1...Int(UInt32.max), prompt: "4050")
            }
        }
    }

    /// Empty is the usual one.
    private func number(_ setting: Setting<Int>) -> Binding<Int?> {
        Binding { file[setting] == setting.fallback ? nil : file[setting] } set: { file[setting] = $0 ?? setting.fallback }
    }

    /// What the processor of the host can do, and what is set already.
    private var choices: [Choice<String>] {
        let model = session.nodeDetails[machine.node]?.processor.model ?? ""
        let isAMD = model.contains("EPYC") || !file[.memoryEncryption].isEmpty
        let isIntel = model.contains("Xeon") && session.version.isAtLeast("9.1") || !file[.intelMemoryEncryption].isEmpty
        return [Choice("", "Non")]
            + (isAMD ? [Choice("std", "AMD SEV"), Choice("es", "AMD SEV-ES"), Choice("snp", "AMD SEV-SNP")] : [])
            + (isIntel ? [Choice("tdx", "Intel TDX")] : [])
    }

    /// One or the other, never both.
    private var choice: Binding<String> {
        Binding { file[.memoryEncryption].isEmpty ? file[.intelMemoryEncryption] : file[.memoryEncryption] } set: { kind in
            withAnimation(Motion.layout) {
                file[.memoryEncryption] = kind == "tdx" ? "" : kind
                file[.intelMemoryEncryption] = kind == "tdx" ? kind : ""
            }
        }
    }
}

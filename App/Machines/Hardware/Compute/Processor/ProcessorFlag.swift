import Foundation

/// What Proxmox lets a machine say about its processor, whatever its type.
nonisolated enum ProcessorFlag: String, CaseIterable, Identifiable, Sendable {
    case aes, pages = "pdpe1gb", sharedFlush = "hv-tlbflush", nestedHyperV = "hv-evmcs", nesting = "nested-virt"
    case pcid, intelSpectre = "spec-ctrl", intelBypass = "ssbd", sampling = "md-clear"
    case amdSpectre = "ibpb", amdBypass = "virt-ssbd", amdFastBypass = "amd-ssbd", amdNoBypass = "amd-no-ssb"

    enum Group {
        case speed, intel, amd

        var title: String {
            switch self {
            case .speed: "Performances"
            case .intel: "Correctifs Intel"
            case .amd: "Correctifs AMD"
            }
        }

        /// Those that make sense on this host first.
        static func ordered(for host: String?) -> [Group] {
            host?.localizedCaseInsensitiveContains("AMD") == true ? [.speed, .amd, .intel] : [.speed, .intel, .amd]
        }
    }

    var id: String { rawValue }

    var group: Group {
        switch self {
        case .aes, .pages, .sharedFlush, .nestedHyperV, .nesting: .speed
        case .pcid, .intelSpectre, .intelBypass, .sampling: .intel
        case .amdSpectre, .amdBypass, .amdFastBypass, .amdNoBypass: .amd
        }
    }

    var title: String {
        switch self {
        case .aes: "Chiffrement AES"
        case .pages: "Pages de 1\u{00A0}Go"
        case .sharedFlush: "Windows sur hôte chargé"
        case .nestedHyperV: "Hyper-V imbriqué"
        case .nesting: "Virtualisation imbriquée"
        case .pcid: "Meltdown à moindre coût"
        case .intelSpectre, .amdSpectre: "Spectre"
        case .intelBypass, .amdBypass: "Spectre v4"
        case .sampling: "MDS"
        case .amdFastBypass: "Spectre v4, plus rapide"
        case .amdNoBypass: "Épargné par Spectre v4"
        }
    }

    var explanation: String {
        switch self {
        case .aes: "Chiffre avec les instructions du processeur."
        case .pages: "Laisse le système de la machine utiliser des pages de mémoire de 1\u{00A0}Go."
        case .sharedFlush: "Accélère Windows quand l’hôte est surchargé. Peut causer des écrans bleus sur de vieux processeurs."
        case .nestedHyperV: "Accélère les machines virtuelles lancées dans Windows. Intel seulement."
        case .nesting: "Laisse la machine lancer ses propres machines virtuelles. Demande un type de la même marque que l’hôte."
        case .pcid: "Réduit le coût du correctif de Meltdown, de Westmere à Ivy Bridge."
        case .intelSpectre: "Améliore la protection contre Spectre sur Intel."
        case .intelBypass: "Protège de Speculative Store Bypass sur Intel."
        case .sampling: "Dit au système de la machine que la faille MDS est corrigée."
        case .amdSpectre: "Améliore la protection contre Spectre sur AMD."
        case .amdBypass: "Protège de Speculative Store Bypass sur AMD."
        case .amdFastBypass: "Rend cette protection plus rapide sur AMD, avec virt-ssbd."
        case .amdNoBypass: "Dit au système de la machine que l’hôte AMD n’est pas concerné."
        }
    }

    /// - Parameter version: that of the host, `8.4.21`.
    func exists(in version: String?) -> Bool {
        self != .nesting || version.isAtLeast("9.1")
    }
}

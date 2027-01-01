import Foundation
import ProxmoxKit

/// The name of a snapshot, from what a person types.
nonisolated enum SnapshotName {
    /// `Avant mise à jour` becomes `Avant-mise-a-jour`: people think in words, Proxmox takes neither spaces nor accents.
    static func spelled(_ text: String) -> String {
        let plain = text.replacing("œ", with: "oe").replacing("æ", with: "ae").folding(options: .diacriticInsensitive, locale: .french)
        return String(plain.compactMap { character -> Character? in
            if character.isASCII, character.isLetter || character.isNumber || character == "_" || character == "-" { return character }
            return character.isWhitespace || character.isPunctuation ? "-" : nil
        })
    }

    /// - Parameter taken: the names of the other snapshots of the machine.
    static func check(_ name: String, among taken: [Snapshot.ID]) -> TypingCheck {
        if name.isEmpty { return .empty }
        if taken.contains(name) { return .wrong("Ce nom est déjà pris") }
        if Snapshot.isValid(name: name) { return .valid }
        if name.first?.isLetter == false { return .wrong("Un nom commence par une lettre") }
        if name.count > 40 { return .wrong("40 caractères au plus") }
        return name.count < 2 ? .unfinished("Deux caractères au moins") : .wrong("Proxmox garde ce nom pour lui")
    }
}

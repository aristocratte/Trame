import Foundation

/// Why the conversation cannot go on, in the words the person reads.
struct Fault: LocalizedError, Equatable {
    let reason: String

    var errorDescription: String? { reason }
}

extension Fault {
    static let notAScreen = Fault(reason: "Ce qui a répondu n’est pas l’écran d’une machine.")
    static let noMemory = Fault(reason: "Il n’y a plus assez de mémoire pour l’écran de la machine.")
    static let hungUpEarly = Fault(reason: "La machine a raccroché avant d’ouvrir son écran.")

    /// `words` are the machine's own, when it gave some.
    static func refused(_ words: String) -> Fault {
        Fault(reason: words.isEmpty ? "La machine a refusé d’ouvrir son écran." : "La machine a refusé d’ouvrir son écran\u{00A0}: \(words)")
    }

    static func unknownSignIn(_ kinds: [UInt32]) -> Fault {
        Fault(reason: "La machine demande une identification inconnue (type \(kinds.map(String.init).joined(separator: ", "))).")
    }

    /// The machine lies or is broken: nothing it says after that can be trusted.
    static func nonsense(_ what: String) -> Fault {
        Fault(reason: "La machine a envoyé une image illisible (\(what)).")
    }
}

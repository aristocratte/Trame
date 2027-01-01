import CoreImage.CIFilterBuiltins
import ProxmoxKit
import SwiftUI

nonisolated struct FactorDraft: Hashable {
    enum Kind: Hashable { case codes, recovery }

    var user: UserID
    var kind = Kind.codes
    /// The same when it is opened again: the application may have it already.
    let seed = CodeSeed()
    var name = "Téléphone"
    var code = ""

    init(for user: UserID) { self.user = user }

    /// Six digits, with or without a blank in the middle.
    var codeCheck: TypingCheck {
        let digits = code.filter { !$0.isWhitespace }
        if digits.isEmpty { return .empty }
        if !digits.allSatisfy({ $0.isASCII && $0.isNumber }) || digits.count > 6 { return .wrong("Six chiffres") }
        return digits.count < 6 ? .unfinished("Six chiffres") : .valid
    }
}

/// Asks somebody for something more than his password.
struct FactorSheet: View {
    let desk: AccountsDesk
    let accounts: Accounts
    @State var draft: FactorDraft

    var body: some View {
        // Proxmox makes them once: the old ones have to go first.
        let hasRecovery = desk.guarded.value?.first { $0.id == draft.user }?.factors.contains { $0.kind == .recovery } == true
        SheetFrame(
            title: "Double authentification", symbol: "lock.shield", confirmation: draft.kind == .codes ? "Ajouter" : "Créer les codes", isReady: draft.kind == .codes ? draft.codeCheck == .valid : !hasRecovery, width: 520
        ) {
            desk.add(draft)
        } content: {
            Field(title: "Pour") { PickerField(title: "Pour", selection: $draft.user, choices: accounts.users.map { Choice($0.id, "\($0.id)") }) }
            Field(title: "Genre") { Segments(choices: [Choice(.codes, "Codes d’une application"), Choice(.recovery, "Codes de secours")], selection: $draft.kind) }
            if draft.kind == .codes {
                HStack(alignment: .top, spacing: 20) {
                    QRPicture(text: draft.seed.link(for: draft.user, on: desk.session.name)).frame(width: 168, height: 168)
                    VStack(alignment: .leading, spacing: 16) {
                        Field(title: "À lire avec l’application, ou à y taper") { Text(draft.seed.secret).font(.code).textSelection(.enabled).foregroundStyle(Theme.ink) }
                        Field(title: "Code affiché par l’application") { CheckedEntry(title: "Code", text: $draft.code, prompt: "123 456", check: draft.codeCheck) }
                    }
                }
                Field(title: "Note") { TextEntry(title: "Note", text: $draft.name) }
            } else if hasRecovery {
                Explanation(text: "Il en a déjà\u{00A0}: retirez-les d’abord")
            }
        }
    }
}

/// Dark on white whatever the appearance: that is what telephones read.
private struct QRPicture: View {
    let text: String

    var body: some View {
        if let picture {
            Image(decorative: picture, scale: 1).interpolation(.none).resizable().padding(10).background(.white, in: .rect(cornerRadius: Radius.tile))
        }
    }

    private var picture: CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}

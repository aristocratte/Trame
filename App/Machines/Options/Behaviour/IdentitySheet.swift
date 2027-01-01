import ProxmoxKit
import SwiftUI

/// The label under the computer a virtual machine believes it is.
struct IdentitySheet: View {
    @State var identity: SystemIdentity
    let confirm: (SystemIdentity) -> Void

    init(identity: SystemIdentity, confirm: @escaping (SystemIdentity) -> Void) {
        _identity = State(initialValue: identity)
        self.confirm = confirm
    }

    private var isIdentifier: Bool { identity.uuid.isEmpty || TypedText.uuid(identity.uuid) != nil }

    var body: some View {
        SheetFrame(title: "Identité du matériel", symbol: "barcode", confirmation: "Valider", isReady: isIdentifier) {
            identity.uuid = TypedText.uuid(identity.uuid) ?? ""
            confirm(identity)
        } content: {
            Field(title: "UUID") {
                HStack(alignment: .top, spacing: 8) {
                    CheckedEntry(title: "UUID", text: $identity.uuid, prompt: "Vide", fault: isIdentifier ? nil : "Un UUID entier, 32 chiffres et lettres de a à f")
                    Button("Nouvel UUID") { identity.uuid = UUID().uuidString.lowercased() }.buttonStyle(.secondary)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), alignment: .leading, spacing: 16) {
                field("Fabricant", \.manufacturer, prompt: "QEMU")
                field("Produit", \.product, prompt: "Standard PC")
                field("Version", \.version)
                field("Numéro de série", \.serial)
                field("Référence (SKU)", \.sku)
                field("Famille", \.family)
            }
        }
    }

    private func field(_ title: String, _ value: WritableKeyPath<SystemIdentity, String>, prompt: String = "Vide") -> some View {
        Field(title: title) {
            TextEntry(title: title, text: Binding { identity[keyPath: value] } set: { identity[keyPath: value] = $0 }, prompt: prompt)
        }
    }
}

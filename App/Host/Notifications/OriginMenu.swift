import ProxmoxKit
import SwiftUI

/// What is rarely done to something: delete it, or put it back when it is Proxmox's own.
struct OriginMenu: View {
    let origin: NotificationOrigin
    let question: String
    let consequence: String?
    let remove: () -> Void
    @State private var isAsking = false

    var body: some View {
        IconMenu(title: "Autres actions") {
            if origin == .own { CommandItem(title: "Supprimer…", symbol: "trash") { isAsking = true } } else {
                CommandItem(title: "Remettre comme à l’origine", symbol: "arrow.uturn.backward", obstacle: origin == .builtIn ? "Rien n’y a été changé" : nil, perform: remove)
            }
        }
        .popover(isPresented: $isAsking, arrowEdge: .bottom) { Confirmation(question: question, consequence: consequence, confirmation: "Supprimer", perform: remove) }
    }
}

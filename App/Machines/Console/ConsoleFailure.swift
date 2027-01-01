import ProxmoxKit

nonisolated extension ProxmoxError {
    /// Why a console does not open, or no longer talks. The line gives its reasons in English; the others are Proxmox's own.
    var consoleExplanation: String {
        switch self {
        case .rejected("The machine is off."): "La machine est éteinte."
        case .rejected("This virtual machine has no serial port."): "Elle n’a pas de port série."
        case .rejected("This virtual machine has no screen to show."): "Elle n’a pas d’écran à montrer."
        case .rejected("The console has expired. Open it again."): "Elle a mis trop de temps à s’ouvrir."
        case .rejected("Something in front of Proxmox does not let WebSockets through."):
            "Ce qui se trouve devant Proxmox, un proxy sans doute, ne laisse pas passer les WebSockets."
        case .rejected(let message) where message.hasPrefix("Proxmox turned the terminal down."):
            "Avant les versions 8.4.19 et 9.1.9, Proxmox n’ouvre pas de terminal à un jeton d’API. Une mise à jour suffit."
        case .unreachable("The other side has hung up."): "Le serveur a raccroché."
        case .unreachable(let reason) where reason.hasPrefix("No answer within"): "Le serveur ne répond pas."
        default: explanation
        }
    }
}

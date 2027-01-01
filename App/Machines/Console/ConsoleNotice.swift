import ProxmoxKit

/// What is said where the console would be, and what to press for it to be there.
nonisolated struct ConsoleNotice: Hashable {
    let symbol: String
    let title: String
    var detail: String?
    /// To copy, and to run in the machine.
    var command: String?
    /// The one that leads to the console comes last.
    var steps: [Step] = []
    /// It goes away by itself.
    var isWorking = false

    enum Step: Hashable {
        case connectServer
        case wake(MachineCommand)
        case restart
        case reconnect, retry
        case readAgain
        case addSerialPort
        case giveScreen
        case showCard(slot: String)
        case showAccess
        case pressReturn
        case showWindow, leaveWindow
    }
}

extension ConsoleNotice {
    /// Of a page whose console has gone to a window of its own.
    static let elsewhere = ConsoleNotice(symbol: "macwindow", title: "La console est dans sa fenêtre", steps: [.leaveWindow, .showWindow])

    /// `nil` when the console speaks for itself.
    /// - Parameter status: what the machine is doing, in the words of its header.
    init?(_ standing: ConsoleStanding, of machine: Machine, status: String) {
        let name = machine.name
        switch standing {
        case .live, .reading: return nil
        case .connecting: self.init(symbol: "cable.connector", title: "Connexion…", isWorking: true)
        case .busy: self.init(symbol: machine.symbol, title: status, isWorking: true)

        case .copy: self.init(symbol: "server.rack", title: "Une copie n’a pas de console", steps: [.connectServer])
        case .template: self.init(symbol: "square.stack.3d.up", title: "Un modèle n’a pas de console")
        case .unknown: self.init(symbol: "wifi.exclamationmark", title: "Pas de nouvelles du serveur \(name.withDe)")
        case .unreadable(let reason): self.init(symbol: "exclamationmark.triangle", title: "Sa configuration ne se lit pas", detail: reason, steps: [.readAgain])

        case .resting(let command):
            switch machine.state {
            case .paused: self.init(symbol: "pause", title: "\(name) est en pause", steps: [.wake(command)])
            case _ where command == .resume: self.init(symbol: "moon", title: "\(name) est en veille", steps: [.wake(command)])
            default: self.init(symbol: "power", title: "\(name) est éteinte", steps: [.wake(command)])
            }

        case .ended(.hungUp): self.init(symbol: "rectangle.portrait.and.arrow.right", title: "Session terminée", steps: [.reconnect])
        case .ended(.broken(let reason)): self.init(symbol: "cable.connector.slash", title: "Connexion perdue", detail: reason, steps: [.reconnect])
        case .ended(.refused(let reason)): self.init(symbol: "exclamationmark.triangle", title: "La console ne s’ouvre pas", detail: reason, steps: [.retry])
        case .ended(.forbidden(let message)):
            self.init(symbol: "lock", title: "Il manque un droit à votre compte", detail: Self.right(in: message), steps: [.retry, .showAccess])

        case .closed(let kind, let gap): self.init(kind, gap, of: machine)
        }
    }

    /// Of a terminal that is open, and shows nothing.
    init?(_ silence: TerminalSilence.Depth, of machine: Machine) {
        switch silence {
        case .none: return nil
        case .waitingForReturn: self.init(symbol: "terminal", title: "Connecté à \(machine.name)", steps: [.pressReturn])
        case .deaf where machine.kind == .virtualMachine:
            // Whoever comes second finds the port mute, and a system may well have nothing to say on it.
            self.init(
                symbol: "cable.connector", title: "Rien ne répond sur le port série",
                detail: "Il n’accepte qu’une console à la fois\u{00A0}: fermez celle du navigateur si elle est ouverte. Sinon, donnez-lui une session dans Linux\u{00A0}:",
                command: Self.login, steps: [.reconnect]
            )
        case .deaf: self.init(symbol: "terminal", title: "\(machine.name) ne répond pas", steps: [.reconnect])
        }
    }

    private static let login = "sudo systemctl enable --now serial-getty@ttyS0"

    private init(_ kind: ConsoleKind, _ gap: ConsoleOffer.Gap, of machine: Machine) {
        let name = machine.name
        // One that is off starts with it.
        let isOn = machine.load != nil
        let symbol = kind == .screen ? "display" : "cable.connector"
        let part = kind == .screen ? "L’écran" : "Le port série"
        switch gap {
        case .missing(.serialPort): self.init(symbol: symbol, title: "Pour un terminal, il faut un port série", steps: [.addSerialPort])
        case .missing(.displayOffSerialPort):
            self.init(
                // Said as a setting: the usual machine has one, and nothing is broken here.
                symbol: symbol, title: "\(name) est réglée sans écran",
                detail: "Tout s’affiche dans son terminal, qui reste." + (isOn ? "\nUn redémarrage suffit pour lui ajouter un écran." : ""), steps: [.giveScreen]
            )
        case .missing(.display):
            self.init(symbol: symbol, title: "\(name) n’a pas d’écran", detail: isOn ? "Un redémarrage suffit pour lui en ajouter un." : nil, steps: [.giveScreen])
        case .missing(.displayOffCard(let slot)):
            self.init(symbol: symbol, title: "L’image \(name.withDe) sort de sa carte graphique", steps: [.showCard(slot: slot)])
        case .onceApplied: self.init(symbol: symbol, title: "\(part) sera là une fois la modification appliquée")
        case .atNextStart: self.init(symbol: symbol, title: "\(part) sera là au prochain démarrage", steps: [.restart])
        }
    }

    /// `VM.Console sur /vms/110`, out of `Permission check failed (/vms/110, VM.Console)`.
    private static func right(in message: String) -> String {
        guard let match = message.firstMatch(of: /\((\/\S*), ([A-Za-z.|]+)\)/) else { return message }
        return "\(match.2) sur \(match.1)"
    }
}

nonisolated extension ConsoleNotice.Step {
    /// That of the same command elsewhere in the app.
    var symbol: String? {
        if case .wake(let command) = self { command.symbol } else { nil }
    }

    var title: String {
        switch self {
        case .connectServer: "Se connecter à mon serveur"
        case .wake(let command): command.title
        case .restart: "Redémarrer"
        case .reconnect: "Se reconnecter"
        case .retry, .readAgain: "Réessayer"
        case .addSerialPort: "Ajouter un port série"
        case .giveScreen: "Lui ajouter un écran"
        case .showCard: "Voir la carte"
        case .showAccess: "Voir les accès"
        case .pressReturn: "Appuyer sur Entrée"
        case .showWindow: "Afficher la fenêtre"
        case .leaveWindow: "La ramener ici"
        }
    }
}

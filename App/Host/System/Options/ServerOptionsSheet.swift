import ProxmoxKit
import SwiftUI

/// The options of the whole server, those that are often wanted first.
struct ServerOptionsSheet: View {
    @State var options: ServerOptions
    let host: Host
    let save: (ServerOptions) -> Void

    var body: some View {
        SheetFrame(title: "Options de Proxmox", symbol: "slider.horizontal.3", confirmation: "Enregistrer", isReady: isReady, width: 600) {
            save(options)
        } content: {
            HStack(alignment: .top, spacing: 16) {
                Field(title: "Clavier des consoles") { PickerField(title: "Clavier des consoles", selection: $options.keyboard.orEmpty, choices: KeyboardLayout.choices) }
                Field(title: "Langue de l’interface web") { PickerField(title: "Langue de l’interface web", selection: $options.language.orEmpty, choices: OptionWords.languages) }
            }
            HStack(alignment: .top, spacing: 16) {
                Field(title: "Expéditeur des courriels") { CheckedEntry(title: "Expéditeur des courriels", text: $options.sender.orEmpty, prompt: "root@\(host.id)", check: SystemChecks.mail(options.sender ?? "")) }
                Field(title: "Proxy pour les téléchargements") { CheckedEntry(title: "Proxy pour les téléchargements", text: $options.proxy.orEmpty, prompt: "Aucun", check: SystemChecks.proxy(options.proxy ?? "")) }
            }
            HStack(alignment: .top, spacing: 16) {
                Field(title: "Numéros des nouvelles machines") {
                    HStack(spacing: 10) {
                        NumberEntry(title: "Premier numéro", value: $options.firstNumber, range: 100...999_999_998, prompt: "100")
                        Text("à").font(.text).foregroundStyle(Theme.secondary)
                        NumberEntry(title: "Dernier numéro", value: $options.lastNumber, range: 100...999_999_998, prompt: "999999")
                    }
                }
                Field(title: "Début des adresses MAC") { CheckedEntry(title: "Début des adresses MAC", text: $options.cardPrefix.orEmpty, prompt: "BC:24:11", check: SystemChecks.cardPrefix(options.cardPrefix ?? "")) }
            }
            if let numbersFault { Explanation(text: numbersFault) }
            AdvancedFold { ServerOptionsDetails(options: $options, isAlone: host.snapshot.nodes.count == 1) }
        }
    }

    private var numbersFault: String? { (options.firstNumber ?? 100) <= (options.lastNumber ?? 999_999) ? nil : "Le dernier numéro doit être plus grand que le premier" }

    private var isReady: Bool {
        let checks = [SystemChecks.mail(options.sender ?? ""), SystemChecks.proxy(options.proxy ?? ""), SystemChecks.cardPrefix(options.cardPrefix ?? ""), SystemChecks.network(options.movingNetwork ?? "")]
        return numbersFault == nil && checks.allSatisfy(\.isAcceptable)
    }
}

/// Those that are rarely touched.
private struct ServerOptionsDetails: View {
    @Binding var options: ServerOptions
    /// With one host, nothing ever moves from one to the other.
    let isAlone: Bool

    var body: some View {
        Field(title: "Débit le plus élevé") {
            VStack(spacing: 2) {
                ForEach(ServerOptions.LimitedWork.allCases.filter { !isAlone || $0 != .migration }, id: \.self) { work in
                    AnswerRow(title: work.title, symbol: "gauge.with.dots.needle.33percent") {
                        // Proxmox counts in KiB, people in megabytes.
                        NumberEntry(title: work.title, value: Binding { options[limit: work].map { Double($0) / 1024 } } set: { options[limit: work] = $0.map { max(1, Int($0 * 1024)) } }, unit: "Mo/s", range: 0.1...1e6, prompt: "Sans limite").frame(width: 168)
                    }
                }
            }
        }
        AnswerRow(title: "Machines traitées en même temps", symbol: "square.stack.3d.up") { NumberEntry(title: "Machines traitées en même temps", value: $options.workers, range: 1...64, prompt: "4").frame(width: 118) }
        AnswerRow(title: "Console de l’interface web", symbol: "terminal") { PickerField(title: "Console de l’interface web", selection: $options.console.orEmpty, choices: OptionWords.consoles).frame(width: 168) }
        if !isAlone { moves }
        Field(title: "Message avant la connexion à l’interface web") { ParagraphEntry(title: "Message avant la connexion", text: $options.greeting, prompt: "Aucun") }
        HStack(alignment: .top, spacing: 16) {
            ForEach(ServerOptions.SecurityKeyPart.allCases, id: \.self) { part in Field(title: part.title) { TextEntry(title: part.title, text: $options[securityKeys: part].orEmpty, prompt: part.example) } }
        }
        .help("WebAuthn\u{00A0}: comment les clés de sécurité connaissent ce serveur, dans un navigateur")
    }

    @ViewBuilder private var moves: some View {
        AnswerRow(title: "Chiffrer les machines qui changent de serveur", symbol: "lock") { Switch(title: "Chiffrer les machines qui changent de serveur", isOn: $options.encryptsMoves) }
        AnswerRow(title: "Réseau qu’elles prennent", symbol: "network") { CheckedEntry(title: "Réseau qu’elles prennent", text: $options.movingNetwork.orEmpty, prompt: "Celui du groupe", check: SystemChecks.network(options.movingNetwork ?? "")).frame(width: 200) }
        AnswerRow(title: "Quand un serveur s’éteint, ses machines à garder allumées", symbol: "heart") {
            PickerField(title: "Quand un serveur s’éteint", selection: $options.shutdownPolicy, choices: ServerOptions.ShutdownPolicy.allCases.map { Choice($0, $0.title) }).frame(width: 200)
        }
        AnswerRow(title: "Les répartir selon leur mémoire et leur processeur", symbol: "scalemass") { Switch(title: "Les répartir selon leur mémoire et leur processeur", isOn: $options.weighsMachines) }
        AnswerRow(title: "Les répartir à chaque démarrage", symbol: "arrow.triangle.branch") { Switch(title: "Les répartir à chaque démarrage", isOn: $options.spreadsAtStart) }
    }
}

extension Binding where Value == String? {
    /// An empty field stands for what is not set.
    fileprivate var orEmpty: Binding<String> { Binding<String> { wrappedValue ?? "" } set: { wrappedValue = $0.isEmpty ? nil : $0 } }
}

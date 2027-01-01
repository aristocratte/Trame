import ProxmoxKit
import SwiftUI

/// What is rarely changed about a scheduled backup.
struct JobFineOptions: View {
    @Binding var job: BackupJob
    let nodes: [Node.ID]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnswerRow(title: "Rattraper une sauvegarde manquée", symbol: "clock.arrow.circlepath") { Switch(title: "Rattraper une sauvegarde manquée", isOn: $job.catchesUp) }
                .help("repeat-missed\u{00A0}: si le serveur était éteint à l’heure dite, elle part dès son retour.")
            AnswerRow(title: "Empêcher la suppression", symbol: "lock") { Switch(title: "Empêcher la suppression", isOn: $job.isProtected) }
                .help("protected\u{00A0}: Proxmox ne supprime alors jamais ces sauvegardes, même au-delà du nombre à garder.")
            AnswerRow(title: "Compression", symbol: "arrow.down.right.and.arrow.up.left") {
                Segments(choices: BackupOptions.Compression.allCases.map { Choice($0, $0.title) }, selection: $job.compression)
            }
            AnswerRow(title: "Prévenir", symbol: "bell") {
                PickerField(title: "Prévenir", selection: $job.notice, choices: [
                    Choice(.automatic, "Selon les destinataires"), Choice(.notifications, "Notifications du serveur"), Choice(.mail, "Par mail"), Choice(.nobody, "Personne"),
                ])
                .frame(width: 230)
            }
            if nodes.count > 1 {
                AnswerRow(title: "Serveur", symbol: "server.rack") {
                    PickerField(title: "Serveur", selection: $job.node, choices: [Choice(Node.ID?.none, "Tous")] + nodes.map { Choice(Optional($0), $0) }).frame(width: 230)
                }
            }
            AnswerRow(title: "Débit maximal", symbol: "gauge.with.dots.needle.33percent") {
                NumberEntry(title: "Débit maximal", value: Binding { job.effort.bandwidth.map { $0 / 1024 } } set: { job.effort.bandwidth = $0.map { $0 * 1024 } }, unit: "Mo/s", prompt: "Illimité").frame(width: 130)
            }
            AnswerRow(title: "Priorité du disque", symbol: "internaldrive") {
                NumberEntry(title: "Priorité du disque", value: $job.effort.diskPriority, range: 0...8, prompt: "7").frame(width: 130)
            }
            .help("ionice\u{00A0}: 0 passe avant tout le reste, 7 laisse passer les autres, 8 n’avance que quand le disque ne fait rien.")
        }
        Field(title: "Destinataires des mails") { TextEntry(title: "Destinataires des mails", text: $job.recipients, prompt: "moi@exemple.fr") }
        Field(title: "Dossiers laissés de côté dans les conteneurs") {
            ParagraphEntry(title: "Dossiers laissés de côté", text: Binding { job.skippedPaths.joined(separator: "\n") } set: { job.skippedPaths = $0.split(whereSeparator: \.isNewline).map(String.init) }, prompt: "/var/cache/*", lines: 1...5)
        }
        Field(title: "Notes") {
            ParagraphEntry(title: "Notes", text: $job.notes, lines: 1...4).help("{{guestname}}, {{vmid}}, {{node}} et {{cluster}} sont remplacés dans chaque sauvegarde.")
        }
        Field(title: "Commentaire") { TextEntry(title: "Commentaire", text: $job.comment) }
        Field(title: "Script du serveur, à chaque étape") { TextEntry(title: "Script", text: $job.script, prompt: "/usr/local/bin/hook.pl") }
    }
}

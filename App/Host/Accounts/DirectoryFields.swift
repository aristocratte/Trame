import ProxmoxKit
import SwiftUI

/// What it takes to read a directory, LDAP or Active Directory.
struct DirectoryFields: View {
    @Binding var draft: RealmDraft

    var body: some View {
        Field(title: "Serveur") { CheckedEntry(title: "Serveur", text: $draft.realm.server, prompt: "ldap.example.com", check: draft.serverCheck) }
        if draft.realm.kind == .ad {
            Field(title: "Domaine") { TextEntry(title: "Domaine", text: $draft.realm.domain, prompt: "maison.lan") }
        } else {
            Field(title: "Où sont les personnes") { TextEntry(title: "Où sont les personnes", text: $draft.realm.base, prompt: "ou=people,dc=example,dc=com") }
            Field(title: "Attribut du nom") { TextEntry(title: "Attribut du nom", text: $draft.realm.nameAttribute, prompt: "uid") }
        }
        Field(title: "Chiffrement") {
            Segments(choices: [Choice(.none, "Aucun"), Choice(.tls, "TLS"), Choice(.startTLS, "STARTTLS")], selection: $draft.realm.encryption)
        }
        Field(title: "Lu avec le compte") { TextEntry(title: "Lu avec le compte", text: $draft.realm.reader, prompt: "Aucun, lecture libre") }
        Field(title: "Son mot de passe") { TextEntry(title: "Son mot de passe", text: $draft.secret, prompt: draft.origin?.reader.isEmpty == false ? "Inchangé" : "Aucun", isSecret: true) }
    }
}

struct DirectoryOptions: View {
    @Binding var draft: RealmDraft

    var body: some View {
        AnswerRow(title: "Essayer d’y entrer avant d’enregistrer", symbol: "bolt.horizontal") { Switch(title: "Essayer", isOn: $draft.isTried) }
        if draft.realm.encryption != .none { AnswerRow(title: "Exiger un certificat valable", symbol: "checkmark.seal") { Switch(title: "Exiger un certificat valable", isOn: $draft.realm.checksCertificate) } }
        FieldGrid {
            entry("Serveur de secours", $draft.realm.fallbackServer)
            Field(title: "Port") { NumberEntry(title: "Port", value: $draft.realm.port, range: 1...65535, prompt: draft.realm.encryption == .tls ? "636" : "389") }
            entry("Personnes à prendre (filtre)", $draft.realm.sync.userFilter, "(objectClass=person)")
            entry("Groupes à prendre (filtre)", $draft.realm.sync.groupFilter)
            entry("Classes des personnes", $draft.realm.sync.userClasses, "inetorgperson, person")
            entry("Classes des groupes", $draft.realm.sync.groupClasses, "groupOfNames, group")
            entry("Où sont les groupes", $draft.realm.sync.groupBase, "Au même endroit")
            entry("Attribut du nom des groupes", $draft.realm.sync.groupNameAttribute, "cn")
            entry("Attribut du mail", Binding { draft.realm.sync.attributes["email"] ?? "" } set: { draft.realm.sync.attributes["email"] = $0.isEmpty ? nil : $0 }, "mail")
        }
    }

    private func entry(_ title: String, _ text: Binding<String>, _ prompt: String = "") -> some View { Field(title: title) { TextEntry(title: title, text: text, prompt: prompt) } }
}

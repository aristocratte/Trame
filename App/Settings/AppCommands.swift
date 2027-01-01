import SwiftUI

/// The menus: what the app adds to those every Mac app has.
struct AppCommands: Commands {
    let library: ServerLibrary
    @FocusedValue(Navigator.self) private var navigator

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nouvelle machine") { navigator?.openNewMachine() }
                .keyboardShortcut("n")
                .disabled(navigator == nil || library.isAtDoor)
            Button("Ajouter un serveur…") { library.connect() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(after: .textEditing) {
            Button("Rechercher partout") { navigator?.isSearching.toggle() }
                .keyboardShortcut("k")
                .disabled(navigator == nil || library.isAtDoor)
        }
        CommandGroup(before: .toolbar) {
            Button("Vue d’ensemble") { navigator?.open(.server) }
                .keyboardShortcut("0")
                .disabled(navigator == nil)
            Button("Toutes les tâches") { navigator?.open(.tasks) }
                .disabled(navigator == nil)
            Menu("Serveur") {
                ForEach(HostSection.allCases, id: \.self) { section in
                    Button(section.title, systemImage: section.symbol) { navigator?.open(.host(section)) }
                }
            }
            .disabled(navigator == nil)
            Divider()
        }
        MachineMenuCommands()
        CommandGroup(replacing: .help) {
            Link("Documentation de Proxmox VE", destination: URL(string: "https://pve.proxmox.com/pve-docs/")!)
        }
    }
}

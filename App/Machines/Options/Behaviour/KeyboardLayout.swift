/// The keyboards the console of Proxmox can imitate.
nonisolated enum KeyboardLayout {
    static let choices = [
        Choice("", "Celui du client"), Choice("fr", "Français"), Choice("fr-be", "Français (Belgique)"), Choice("fr-ca", "Français (Canada)"), Choice("fr-ch", "Français (Suisse)"),
        Choice("de", "Allemand"), Choice("de-ch", "Allemand (Suisse)"), Choice("en-us", "Anglais (États-Unis)"), Choice("en-gb", "Anglais (Royaume-Uni)"), Choice("da", "Danois"),
        Choice("es", "Espagnol"), Choice("fi", "Finnois"), Choice("hu", "Hongrois"), Choice("is", "Islandais"), Choice("it", "Italien"), Choice("ja", "Japonais"),
        Choice("lt", "Lituanien"), Choice("mk", "Macédonien"), Choice("nl", "Néerlandais"), Choice("no", "Norvégien"), Choice("pl", "Polonais"), Choice("pt", "Portugais"),
        Choice("pt-br", "Portugais (Brésil)"), Choice("sl", "Slovène"), Choice("sv", "Suédois"), Choice("tr", "Turc"),
    ]
}

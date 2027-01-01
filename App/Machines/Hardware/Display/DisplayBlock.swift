import ProxmoxKit
import SwiftUI

/// What draws the screen of a virtual machine.
struct DisplayBlock: View, OptionHolder {
    let file: MachineFile

    /// The serial port that came with the choice of a terminal, and leaves with it.
    @State private var broughtPort: String?

    private static let display = OptionEntry(
        .display, "Affichage", "display", keywords: "vga carte graphique écran display graphics gpu std virtio virgl 3d spice qxl vmware cirrus terminal série serial none"
    )
    private static let screens = OptionEntry(.display, "Écrans", "rectangle.split.2x1")
    private static let memory = OptionEntry(.displayMemory, "Mémoire vidéo", "memorychip", keywords: "vga memory vram résolution affichage")
    private static let clipboard = OptionEntry(.displayClipboard, "Presse-papiers", "doc.on.clipboard", keywords: "clipboard copier coller vnc spice affichage")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .virtualMachine ? [display, memory, clipboard] : []
    }

    var body: some View {
        Block(title: Self.display.title) {
            VStack(alignment: .leading, spacing: 12) {
                EvenRows {
                    ForEach(common, id: \.self) { card($0) }
                    if current == nil {
                        ChoiceCard(title: file[.display], isSelected: true) {} picture: { DisplayPicture(display: .standard, isChosen: true) }
                    }
                }
                .found(as: Self.display)
                if let current, current.usualMemory != nil {
                    OptionGrid { settings(of: current) }
                }
                AdvancedFold {
                    EvenRows(places: common.count) { ForEach([VirtualDisplay.vmware, .cirrus], id: \.self) { card($0) } }
                }
            }
            .standsIn(for: current?.usualMemory == nil ? [Self.memory, Self.clipboard] : [])
        } actions: {
            TitleMark(Self.display)
        }
    }

    private var current: VirtualDisplay? { VirtualDisplay(file[.display]) }

    /// Those people still choose, and the one in use whatever it is.
    private var common: [VirtualDisplay] {
        var spice = VirtualDisplay.spice(screens: 1)
        var terminal = VirtualDisplay.serial(port: port)
        if let current {
            if current.isSameCard(as: spice) { spice = current }
            if current.isSameCard(as: terminal) { terminal = current }
        }
        return [.standard, .virtio, .virgl, spice, terminal, .absent]
    }

    /// The first serial port one can talk to, or the one to make.
    private var port: Int {
        let slot = file.configuration.slots(of: "serial").first { file[$0] == "socket" } ?? file.configuration.freeSlot(of: "serial", below: 4)
        return slot.flatMap { Int($0.dropFirst("serial".count)) } ?? 0
    }

    private func card(_ display: VirtualDisplay) -> some View {
        let isChosen = current?.isSameCard(as: display) == true
        return ChoiceCard(title: display.title, isSelected: isChosen) {
            withAnimation(Motion.layout) { choose(display) }
        } picture: {
            DisplayPicture(display: display, isChosen: isChosen)
        }
        .help(display.use)
    }

    private func choose(_ display: VirtualDisplay) {
        if let broughtPort { file[broughtPort] = nil }
        broughtPort = nil
        if case .serial(let port) = display, file["serial\(port)"] == nil {
            broughtPort = "serial\(port)"
            file["serial\(port)"] = "socket"
        }
        if VirtualDisplay(file.kept[.display]) == display {
            // With the memory and the clipboard it had.
            file["vga"] = file.kept["vga"]
        } else {
            file[.display] = display.text
            if display.usualMemory == nil { (file[.displayMemory], file[.displayClipboard]) = (nil, "") }
        }
    }

    @ViewBuilder private func settings(of display: VirtualDisplay) -> some View {
        if case .spice(let screens) = display {
            OptionRow(Self.screens) {
                Segments(choices: (1...4).map { Choice($0, String($0)) }, selection: Binding { screens } set: { file[.display] = VirtualDisplay.spice(screens: $0).text })
            }
            .help("Pour Windows. Linux ajoute les autres écrans lui-même.")
        }
        NumberRow(Self.memory, value: file.binding(.displayMemory), unit: "Mo", range: 4...512, prompt: display.usualMemory.map { "\($0)\u{00A0}Mo" } ?? "")
        OptionRow(Self.clipboard) {
            Segments(choices: [Choice("", display.hasSpice ? "SPICE" : "Aucun"), Choice("vnc", "VNC")], selection: file.binding(.displayClipboard))
        }
        .help("Celui de VNC demande les outils SPICE dans la machine, et empêche de la migrer en marche.")
    }
}

extension VirtualDisplay {
    fileprivate var title: String {
        switch self {
        case .standard: "VGA standard"
        case .virtio: "VirtIO-GPU"
        case .virgl: "VirGL"
        case .vmware: "VMware"
        case .cirrus: "Cirrus"
        case .spice: "SPICE"
        case .serial: "Terminal série"
        case .absent: "Aucun"
        }
    }

    /// When to choose it, in one sentence.
    fileprivate var use: String {
        switch self {
        case .standard: "Marche avec tous les systèmes, sans pilote."
        case .virtio: "Rapide et en haute définition, avec les pilotes VirtIO."
        case .virgl: "Comme VirtIO-GPU, avec la 3D calculée par la carte graphique de l’hôte."
        case .vmware: "Pour un système venu de VMware."
        case .cirrus: "Pour un système très ancien, faute de mieux."
        case .spice: "Plusieurs écrans, le son et le copier-coller, avec un client SPICE."
        case .serial: "Du texte seulement, sur un port série."
        case .absent: "Sans image, par exemple quand la machine a sa propre carte graphique."
        }
    }
}

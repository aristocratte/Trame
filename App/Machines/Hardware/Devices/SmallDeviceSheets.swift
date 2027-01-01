import ProxmoxKit
import SwiftUI

/// A serial or parallel port. A serial one can also end in a console of the server.
struct PortSheet: View {
    let kind: DeviceKind
    let file: MachineFile
    let isNew: Bool
    let slot: String

    @State private var isConsole: Bool
    @State private var path: String

    init(kind: DeviceKind, file: MachineFile, draft: PartDraft, isNew: Bool) {
        (self.kind, self.file, self.isNew, slot) = (kind, file, isNew, draft.slot)
        let port = draft.text ?? ""
        _isConsole = State(initialValue: port == "socket")
        _path = State(initialValue: port == "socket" ? "" : port)
    }

    var body: some View {
        SheetFrame(title: kind.title, symbol: kind.symbol, confirmation: isNew ? "Ajouter" : "Valider", isReady: isConsole || check == .valid) {
            file[slot] = isConsole ? "socket" : path
        } content: {
            if kind == .serialPort {
                Segments(choices: [Choice(true, "Console du serveur"), Choice(false, "Port du serveur")], selection: $isConsole)
                    .help("Une console s’ouvre avec qm terminal. Elle peut aussi servir d’écran.")
            }
            if !isConsole {
                Field(title: "Chemin") {
                    CheckedEntry(title: "Chemin", text: $path, prompt: kind == .serialPort ? "/dev/ttyS0" : "/dev/parport0", check: check)
                }
            }
        }
    }

    private var check: TypingCheck {
        let check = TypingCheck.path(path, startingWith: "/dev/")
        guard check == .valid, kind == .parallelPort else { return check }
        // Proxmox takes no other.
        return path.wholeMatch(of: /\/dev\/(parport|usb\/lp)[0-9]+/) != nil ? .valid : .unfinished("/dev/parport0 ou /dev/usb/lp0")
    }
}

struct SoundCardSheet: View {
    let file: MachineFile
    let isNew: Bool
    @State var draft: PartDraft

    var body: some View {
        SheetFrame(title: DeviceKind.soundCard.title, symbol: DeviceKind.soundCard.symbol, confirmation: isNew ? "Ajouter" : "Valider") {
            file.plug(draft)
        } content: {
            Field(title: "Modèle") { Segments(choices: SoundCard.choices, selection: $draft.setting { _ in .soundCard }) }
            Field(title: "Sortie") {
                Segments(choices: [Choice("spice", "Par SPICE"), Choice("none", "Aucune")], selection: $draft.setting { _ in .soundOutput })
            }
        }
    }
}

/// Where a machine gets good random numbers from.
struct RandomSourceSheet: View {
    let file: MachineFile
    let isNew: Bool
    @State var draft: PartDraft

    var body: some View {
        SheetFrame(title: DeviceKind.randomSource.title, symbol: DeviceKind.randomSource.symbol, confirmation: isNew ? "Ajouter" : "Valider") {
            file.plug(draft)
        } content: {
            Field(title: "Source") {
                Segments(choices: ["/dev/urandom", "/dev/random", "/dev/hwrng"].map { Choice($0, $0) }, selection: $draft.setting { _ in .randomSource })
                    .help("hwrng est le générateur du processeur ou de la carte mère du serveur, s’il en a un.")
            }
            Field(title: "Limite") {
                HStack(spacing: 10) {
                    NumberEntry(title: "Limite", value: $draft.setting { _ in .randomBytes }, unit: "octets", prompt: "1024")
                        .frame(width: 118)
                        .help("0\u{00A0}: sans limite")
                    Text("toutes les").font(.text).foregroundStyle(Theme.secondary)
                    NumberEntry(title: "Période", value: $draft.setting { _ in .randomPeriod }, unit: "ms", range: 1...Int(Int32.max), prompt: "1000")
                        .frame(width: 100)
                }
            }
        }
    }
}

/// What to do with a machine that has stopped answering.
struct WatchdogSheet: View {
    let file: MachineFile
    let isNew: Bool
    /// Proxmox VE 9.2 has only one left.
    let offersModels: Bool
    @State var draft: PartDraft

    var body: some View {
        SheetFrame(title: DeviceKind.watchdog.title, symbol: DeviceKind.watchdog.symbol, confirmation: isNew ? "Ajouter" : "Valider") {
            file.plug(draft)
        } content: {
            Field(title: "Quand la machine ne répond plus") {
                PickerField(title: "Quand la machine ne répond plus", selection: $draft.setting { _ in .watchdogAction }, choices: WatchdogAction.choices)
                    .frame(width: 220)
            }
            if offersModels {
                Field(title: "Modèle") { Segments(choices: ["i6300esb", "ib700"].map { Choice($0, $0) }, selection: $draft.setting { _ in .watchdogModel }) }
            }
        }
    }
}

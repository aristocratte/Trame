import ProxmoxKit
import SwiftUI

/// Makes something of free disks, for machines and backups to live on.
struct DiskPlanSheet: View {
    let desk: DisksDesk
    let disks: [HostDisk]
    /// The names of storages that exist.
    let taken: Set<String>

    @State private var plan: DiskPlan

    init(desk: DisksDesk, disks: [HostDisk], taken: Set<String>) {
        (self.desk, self.disks, self.taken) = (desk, disks, taken)
        var plan = DiskPlan()
        plan.disks = disks.map(\.id)
        plan.redundancy = disks.count > 1 ? .mirror : .single
        _plan = State(initialValue: plan)
    }

    var body: some View {
        SheetFrame(title: "Nouvel espace", symbol: "square.stack.3d.up", confirmation: "Effacer et créer", isReady: isReady, isDangerous: true, width: 640) {
            desk.follow("Création \(plan.name.withDe)") { [plan] link, node throws(ProxmoxError) in try await link.make(plan, on: node) }
        } content: {
            Field(title: "Genre") {
                ChoiceGrid(minimum: 136) {
                    ForEach(DiskPlan.Shape.allCases, id: \.self) { shape in
                        ChoiceCard(title: shape.title, isSelected: plan.shape == shape) { choose(shape) } picture: { Image(systemName: shape.symbol).font(.system(size: 26)).foregroundStyle(plan.shape == shape ? Theme.accent : Theme.secondary) }
                            .help(shape.help)
                    }
                }
            }
            Field(title: plan.shape == .zfs ? "Disques" : "Disque") {
                VStack(spacing: 8) { ForEach(disks) { disk in ChoiceLine(title: disk.name, detail: "\(disk.nature)   \(HostDisk.shortPath(disk.path))", isSelected: plan.disks.contains(disk.id)) { toggle(disk.id) } } }
            }
            if plan.shape == .zfs {
                Field(title: "Si un disque lâche") {
                    PickerField(title: "Si un disque lâche", selection: $plan.redundancy, choices: DiskPlan.Redundancy.allCases.filter { $0.fewestDisks <= max(1, plan.disks.count) }.map { Choice($0, $0.title) })
                }
            }
            Field(title: "Nom") { CheckedEntry(title: "Nom", text: $plan.name, prompt: "tank", check: nameCheck) }
            AnswerRow(title: "Ajouter comme stockage", symbol: "internaldrive") { Switch(title: "Ajouter comme stockage", isOn: $plan.addsStorage) }
            if plan.shape == .directory || plan.shape == .zfs {
                AdvancedFold {
                    if plan.shape == .directory {
                        AnswerRow(title: "Système de fichiers", symbol: "doc.text") { Segments(choices: DiskPlan.FileSystem.allCases.map { Choice($0, $0.rawValue) }, selection: $plan.fileSystem) }
                    } else {
                        AnswerRow(title: "Compression", symbol: "arrow.down.right.and.arrow.up.left") {
                            PickerField(title: "Compression", selection: $plan.compression, choices: [Choice("on", "LZ4"), Choice("zstd", "Zstandard"), Choice("gzip", "Gzip"), Choice("zle", "ZLE"), Choice("off", "Aucune")]).frame(width: 150)
                        }
                        AnswerRow(title: "Taille des secteurs", symbol: "square.grid.3x3") { Segments(choices: [Choice(9, "512"), Choice(12, "4 Kio"), Choice(13, "8 Kio")], selection: $plan.sectorSize) }.help("ashift")
                    }
                }
            }
        }
    }

    private var nameCheck: TypingCheck {
        if plan.name.isEmpty { return .empty }
        if taken.contains(plan.name) { return .wrong("Un stockage porte déjà ce nom") }
        return plan.name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_.-]*[A-Za-z0-9]/) != nil ? .valid : plan.name.count == 1 ? .unfinished("Deux caractères au moins") : .wrong("Lettres, chiffres et tirets")
    }

    private var isReady: Bool { nameCheck == .valid && !plan.disks.isEmpty && (plan.shape != .zfs || plan.redundancy.fewestDisks <= plan.disks.count) }

    private func choose(_ shape: DiskPlan.Shape) {
        plan.shape = shape
        if shape != .zfs { plan.disks = Array(plan.disks.prefix(1)) }
    }

    private func toggle(_ disk: HostDisk.ID) {
        if plan.shape != .zfs { plan.disks = [disk] } else if plan.disks.contains(disk) { plan.disks.removeAll { $0 == disk } } else { plan.disks.append(disk) }
        if plan.redundancy.fewestDisks > plan.disks.count { plan.redundancy = plan.disks.count > 1 ? .mirror : .single }
    }
}

nonisolated extension DiskPlan.Shape {
    var title: String {
        switch self {
        case .zfs: "ZFS"
        case .directory: "Dossier"
        case .lvmthin: "LVM-thin"
        case .lvm: "LVM"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .zfs: "checkmark.shield"
        case .directory: "folder"
        case .lvmthin: "square.stack.3d.up"
        case .lvm: "square.stack.3d.down.right"
        }
    }

    fileprivate var help: String {
        switch self {
        case .zfs: "Vérifie et répare ce qu’il contient, résiste à un disque en panne. Demande de la mémoire."
        case .directory: "Un système de fichiers ordinaire, monté dans /mnt/pve."
        case .lvmthin: "Instantanés rapides, et les disques ne prennent que ce qui est écrit."
        case .lvm: "Sans instantanés. Pour un disque partagé entre plusieurs serveurs."
        }
    }
}

nonisolated extension DiskPlan.Redundancy {
    fileprivate var title: String {
        switch self {
        case .single: "Tout est perdu (un seul disque ou à la suite)"
        case .mirror: "Miroir\u{00A0}: tout reste, tant qu’un disque tient"
        case .raid10: "RAID 10\u{00A0}: miroirs mis bout à bout"
        case .raidz: "RAID-Z\u{00A0}: un disque peut lâcher"
        case .raidz2: "RAID-Z2\u{00A0}: deux disques peuvent lâcher"
        case .raidz3: "RAID-Z3\u{00A0}: trois disques peuvent lâcher"
        }
    }
}

import ProxmoxKit
import Testing
@testable import Trame

struct SearchMatchTests {
    /// The titles found, the best first.
    private func found(_ query: String, in entries: [(title: String, otherNames: [String], name: String, keywords: String)]) -> [String] {
        entries.ranked { SearchMatch(query, in: SearchText(title: $0.title, otherNames: $0.otherNames, name: $0.name, keywords: $0.keywords)) }.map(\.element.title)
    }

    private func closeness(_ query: String, title: String, otherNames: [String] = [], name: String = "", keywords: String = "") -> SearchMatch.Closeness? {
        SearchMatch(query, in: SearchText(title: title, otherNames: otherNames, name: name, keywords: keywords))?.closeness
    }

    @Test func `the names of a thing come first, then its words, then its name in Proxmox, then the keywords`() {
        let entries = [
            ("Ordre des disques", [], "order", "boot"), ("Démarrer avec le serveur", [], "onboot", ""), ("Allumage", ["boot order"], "", ""), ("Clé de boot", [], "key", ""),
            ("Boot sécurisé", [], "secure", ""), ("Amorçage", ["boot"], "", ""), ("Boot", [], "x", ""),
        ]
        #expect(found("boot", in: entries) == ["Boot", "Amorçage", "Boot sécurisé", "Clé de boot", "Allumage", "Démarrer avec le serveur", "Ordre des disques"])
    }

    @Test func `what matches equally well stays in order`() {
        #expect(found("mem", in: [("Mémoire", [], "", ""), ("Mémoire minimale", [], "", ""), ("Mémoire vidéo", [], "", "")]) == ["Mémoire", "Mémoire minimale", "Mémoire vidéo"])
        #expect(found("local", in: [("local-lvm", [], "", ""), ("local", [], "", "")]) == ["local", "local-lvm"])
    }

    @Test func `accents, case, ligatures and punctuation do not matter`() {
        #expect(closeness("DEMARRER", title: "Démarrer avec le serveur") == .startOfTitle)
        #expect(closeness("coeurs", title: "Cœurs") == .wholeTitle)
        #expect(closeness("d'ens", title: "Vue d’ensemble") == .startOfWord)
        #expect(closeness("  mémoire ", title: "Mémoire") == .wholeTitle)
    }

    @Test func `each word typed may be found in its own place`() {
        #expect(closeness("serveur dem", title: "Démarrer avec le serveur") == .startOfWord)
        #expect(closeness("agent trim", title: "Rendre l’espace", name: "agent.fstrim_cloned_disks") == .name)
        #expect(closeness("type cpu", title: "Type de processeur", keywords: "cpu host") == .keyword)
    }

    @Test func `the little words of a sentence are not looked for, unless there is nothing else`() {
        #expect(closeness("supprimer la machine", title: "Supprimer…") == .wholeTitle)
        #expect(closeness("agrandir le disque", title: "Volumes", otherNames: ["agrandir un disque"]) == .wholeOtherName)
        #expect(closeness("la", title: "Limiter la mémoire") == .startOfWord)
    }

    @Test func `a word nobody knows does not hide what the others name, and a coincidence is not enough`() {
        let entries = [("Pare-feu", ["port"], "", ""), ("Ports série", [], "", ""), ("Cartes réseau", [], "", "passerelle"), ("Mot", [], "", "")]
        #expect(found("ouvrir le port 443", in: entries) == ["Pare-feu"])
        #expect(found("changer de passe", in: entries).isEmpty)
        // As soon as one thing knows every word, the others are noise.
        #expect(found("ports série", in: entries) == ["Ports série"])
    }

    @Test func `the machine it belongs to may be named, and does not find it alone`() {
        let text = SearchText(title: "Éteindre", owner: "home-lab VM 110")
        #expect(SearchMatch("éteindre home-lab", in: text)?.closeness == .wholeTitle)
        #expect(SearchMatch("éteindre la vm 110", in: text)?.missing == 0)
        #expect(SearchMatch("home-lab", in: text) == nil)
        // The name of the machine hides nothing of its settings.
        #expect(SearchMatch("mem", in: SearchText(title: "Mémoire", owner: "home-lab")) != nil)
    }

    @Test func `one or two letters are not looked for in the middle of a name, nor at the start of a keyword`() {
        #expect(closeness("oo", title: "Démarrer avec le serveur", name: "onboot") == nil)
        #expect(closeness("on", title: "Démarrer avec le serveur", name: "onboot") == .name)
        #expect(closeness("re", title: "Pare-feu", keywords: "règles") == nil)
        #expect(closeness("ip", title: "Adresse", keywords: "ip réseau") == .keyword)
        #expect(closeness("11", title: "home-lab", name: "VM 110") == .name)
        #expect(closeness("ra", title: "Mémoire", otherNames: ["RAM"]) == .startOfOtherName)
    }
}

/// On the settings the app really has, for both kinds of machine.
struct EverydayWordsTests {
    private func first(_ query: String, on machine: Machine.ID) async throws -> PaletteItem.Target? {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
        await session.refresh()
        let snapshot = try #require(session.snapshot)
        let target = CommandTarget(session: session, snapshot: snapshot, machine: try #require(snapshot.machine(machine)), file: MachineFile())
        let items = session.machinePlaces() + target.commands(keeping: nil) + target.tabs + target.settings + session.storagePlaces() + session.ownPlaces
        return items.ranked { SearchMatch(query, in: $0.text) }.first?.element.target
    }

    @Test(arguments: [
        ("ram", .setting("memory.current", on: .hardware)), ("coeurs", .setting("cores", on: .hardware)), ("ip", .setting("ipconfig0.ip", on: .options)),
        ("mot de passe", .setting("cipassword", on: .options)), ("iso", .setting("ide2.media", on: .hardware)), ("démarrage auto", .setting("onboot", on: .options)),
        ("agrandir le disque", .setting("scsi0.file", on: .hardware)), ("disque", .setting("scsi0.file", on: .hardware)), ("sauvegarde", .command(.backUp)),
        ("ouvrir un port", .tab(.firewall)), ("ouvrir le port 443", .tab(.firewall)), ("donner accès", .tab(.access)), ("restaurer une sauvegarde", .tab(.backups)),
        ("ajouter de la ram", .setting("memory.current", on: .hardware)), ("carte graphique", .setting("hostpci0.host", on: .hardware)), ("arrêter", .command(.shutdown)),
        ("renommer la machine", .setting("name", on: .options)), ("notes", .setting("description", on: .summary)), ("home-lab", .place(Place(server: "aris", subject: .machine(110)))),
    ] as [(String, PaletteItem.Target)])
    func `what people type about a virtual machine leads where it is done`(query: String, target: PaletteItem.Target) async throws {
        #expect(try await first(query, on: 110) == target)
    }

    @Test(arguments: [
        ("ram", .setting("memory.current", on: .hardware)), ("ip", .setting("net0.bridge", on: .hardware)), ("disques", .setting("rootfs.volume", on: .hardware)),
        ("agrandir le disque", .setting("rootfs.volume", on: .hardware)), ("docker", .setting("features.nesting", on: .options)), ("nom", .setting("hostname", on: .options)),
        ("iso", .place(Place(server: "aris", subject: .storage("aris/local")))), ("dns", .setting("nameserver", on: .options)),
    ] as [(String, PaletteItem.Target)])
    func `and about a container`(query: String, target: PaletteItem.Target) async throws {
        #expect(try await first(query, on: 109) == target)
    }
}

struct PresentValueTests {
    private let setup = Configuration(["onboot": "1", "boot": "order=scsi0;net0", "cores": "6", "memory": "10240", "balloon": "0", "cpu": "host,flags=+aes", "agent": "1"])

    private func text<Value>(_ setting: Setting<Value>) -> String? {
        PresentValue.text(of: OptionEntry(setting, "", ""), in: setup)
    }

    @Test func `a setting says what it is at, written or not`() {
        #expect(text(.startsAtBoot) == "Activé")
        #expect(text(.isProtected) == "Désactivé")
        #expect(text(.usesGuestAgent) == "Activé")
        #expect(text(.cores) == "6")
        #expect(text(.memory) == "10\u{00A0}Go")
        #expect(text(.processorModel) == "host")
        #expect(text(.bootDevices) == "scsi0, net0")
    }

    @Test func `it says nothing when nothing is set or a few words are not enough`() {
        #expect(text(.processorLimit) == nil)
        #expect(text(.minimumMemory) == nil)
        #expect(text(.nameserver) == nil)
        // Where the page says it otherwise.
        #expect(text(.hotplug) == nil)
        #expect(text(.isUnprivileged) == nil)
        #expect(PresentValue.words(for: "une\nnote") == nil)
        #expect(PresentValue.words(for: String(repeating: "a", count: 40)) == nil)
    }
}

struct MachineCommandTests {
    private static let load = Machine.Load(processor: 0, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(1), received: 0, sent: 0)

    private func situation(
        _ kind: Machine.Kind, _ state: Machine.State, lock: String? = nil, job: MachineJob? = nil, hasOtherNode: Bool = false
    ) -> Situation {
        let machine = Machine(id: 100, node: "pve", kind: kind, name: "web", state: state, limits: .init(cores: 1, memory: 1, disk: 1), tags: [], lock: lock)
        return Situation(machine: machine, job: job, hasOtherNode: hasOtherNode)
    }

    @Test func `what cannot go through says why`() {
        #expect(situation(.virtualMachine, .running(Self.load)).refusal(of: .migrate) == "Il faut un deuxième serveur")
        #expect(situation(.virtualMachine, .running(Self.load), hasOtherNode: true).refusal(of: .migrate) == nil)
        #expect(situation(.container, .running(Self.load)).refusal(of: .hibernate) == "Pour les machines virtuelles")
        #expect(situation(.container, .stopped).refusal(of: .shutdown) == "Elle est éteinte")
        #expect(situation(.container, .stopped, job: .power(.start)).refusal(of: .start) == "Elle est occupée")
    }

    @Test func `the buttons are what makes sense now`() {
        #expect(situation(.container, .running(Self.load)).main == [.reboot, .shutdown])
        #expect(situation(.container, .stopped).main == [.start])
        #expect(situation(.virtualMachine, .paused(Self.load)).main == [.resume])
        #expect(situation(.virtualMachine, .template).main == [.clone])
        #expect(situation(.virtualMachine, .unknown).main.isEmpty)
        #expect(situation(.virtualMachine, .unknown).others.isEmpty)
    }

    @Test func `a container is never offered what only a virtual machine can do`() {
        #expect(situation(.virtualMachine, .running(Self.load)).others.first == [.stop, .reset, .pause, .hibernate])
        #expect(situation(.container, .running(Self.load)).others.first == [.stop])
        #expect(situation(.container, .paused(Self.load)).main.isEmpty)
    }

    @Test func `migrating takes another node, and a template has no snapshots`() {
        #expect(situation(.container, .stopped).others == [[.takeSnapshot, .backUp], [.clone, .convertToTemplate], [.delete]])
        #expect(situation(.container, .stopped, hasOtherNode: true).others == [[.takeSnapshot, .backUp], [.clone, .convertToTemplate, .migrate], [.delete]])
        #expect(situation(.virtualMachine, .template).others == [[.backUp], [.delete]])
    }

    @Test func `while it is busy, only cutting the power of a machine that is shutting down gets through`() {
        let shuttingDown = situation(.virtualMachine, .running(Self.load), job: .power(.shutdown))
        #expect(MachineCommand.allCases.filter(shuttingDown.allows) == [.stop])
        // Proxmox would wait for the lock of the reboot, then give up.
        let rebooting = situation(.virtualMachine, .running(Self.load), job: .power(.reboot))
        #expect(MachineCommand.allCases.filter(rebooting.allows).isEmpty)
        let converting = situation(.virtualMachine, .running(Self.load), job: .convertToTemplate)
        #expect(MachineCommand.allCases.filter(converting.allows).isEmpty)
        let locked = situation(.virtualMachine, .running(Self.load), lock: "backup")
        #expect(MachineCommand.allCases.filter(locked.allows).isEmpty)
    }

    @Test func `a machine that hibernates is locked, and can still go on or be deleted`() {
        let asleep = situation(.virtualMachine, .stopped, lock: "suspended")
        #expect(asleep.main == [.resume])
        #expect(asleep.allows(.resume))
        #expect(asleep.allows(.delete))
        #expect(!asleep.allows(.clone))
    }

    @Test func `obstacles are said before Proxmox refuses`() {
        let (on, off) = (situation(.container, .running(Self.load)).machine, situation(.container, .stopped).machine)
        let virtual = situation(.virtualMachine, .running(Self.load)).machine
        let protected = Configuration(["protection": "1"])
        #expect(Obstacle.before(.delete, for: on, set: protected, holding: 0) == [.isProtected, .isOn])
        #expect(Obstacle.before(.delete, for: off, set: Configuration(), holding: 3).isEmpty)
        #expect(Obstacle.before(.convertToTemplate, for: off, set: Configuration(), holding: 2) == [.hasSnapshots(2)])
        #expect(Obstacle.before(.clone, for: on, set: Configuration(), holding: 0) == [.needsSnapshot])
        #expect(Obstacle.before(.clone, for: on, set: Configuration(), holding: 1).isEmpty)
        // Not known yet.
        #expect(Obstacle.before(.clone, for: on, set: Configuration(), holding: nil).isEmpty)
        #expect(Obstacle.before(.clone, for: virtual, set: Configuration(), holding: 0).isEmpty)
    }
}

struct CloneDraftTests {
    private func machine(_ id: Int, _ name: String, _ state: Machine.State = .stopped) -> Machine {
        Machine(id: id, node: "pve", kind: .container, name: name, state: state, limits: .init(cores: 1, memory: 1, disk: 1), tags: [], lock: nil)
    }

    @Test func `it starts with a name nobody has`() {
        let web = machine(100, "web")
        #expect(CloneDraft(of: web, beside: [web]).name == "web-copie")
        #expect(CloneDraft(of: web, beside: [web, machine(101, "web-copie"), machine(102, "web-copie-2")]).name == "web-copie-3")
        let nameless = CloneDraft(of: machine(110, "VM 110"), beside: [])
        #expect(nameless.name == "VM-110-copie")
        #expect(nameless.nameFlaw == nil)
    }

    @Test func `the number has to be free and one that Proxmox takes`() {
        let others = [machine(100, "web")]
        var draft = CloneDraft(of: others[0], beside: others)
        for number in ["", "99", "cent", "1000000000", "10 1"] {
            draft.number = number
            #expect(draft.options(beside: others) == nil)
        }
        draft.number = "100"
        #expect(draft.numberFlaw(beside: others) == "Pris par web")
        draft.number = "101"
        #expect(draft.options(beside: others) == CloneOptions(id: 101, name: "web-copie"))
    }

    @Test func `the name has to be a host name`() {
        var draft = CloneDraft(of: machine(100, "web"), beside: [])
        for name in ["web", "web-01", "web.maison.fr", "0", "A1"] {
            draft.name = name
            #expect(draft.nameFlaw == nil)
        }
        for name in ["", "-web", "web-", "web_01", "mon web", "été", "web..fr", ".web", String(repeating: "a", count: 64)] {
            draft.name = name
            #expect(draft.nameFlaw != nil)
        }
    }

    @Test func `a linked clone stays on the storage of its template`() {
        var draft = CloneDraft(of: machine(100, "modele", .template), beside: [])
        draft.number = "101"
        draft.storage = "nas"
        #expect(draft.options(beside: [])?.isFull == false)
        #expect(draft.options(beside: [])?.storage == nil)
        draft.isFull = true
        #expect(draft.options(beside: [])?.storage == "nas")
    }
}

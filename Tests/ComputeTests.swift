import Foundation
import ProxmoxKit
import Testing
@testable import Trame

private let mebibyte = Double(MemoryText.mebibyte)
private let gibibyte = Double(MemoryText.gibibyte)

struct SharingTests {
    /// 12 threads: two other machines are on, with 2 and 1.
    private let threads = HostSupply(good: .threads(by: 1), total: 12, others: [.init(id: 109, name: "intranet", amount: 2), .init(id: 100, name: "web", amount: 1)])
    /// 16 Go, 4 of them given.
    private let memory = HostSupply(good: .memory, total: 16 * gibibyte, others: [.init(id: 109, name: "intranet", amount: 4 * gibibyte)])

    private func layout(_ supply: HostSupply, _ part: HostPart, width: Double = 1200) throws -> BarLayout {
        try #require(BarLayout(supply: supply, part: part, width: width))
    }

    @Test func `memory goes by steps that grow with the amount`() {
        let steps = Detents.memory(by: mebibyte)
        #expect(steps.next(after: 256 * mebibyte) == 384 * mebibyte)
        #expect(steps.next(after: gibibyte) == 1.25 * gibibyte)
        #expect(steps.next(after: 4 * gibibyte) == 4.5 * gibibyte)
        #expect(steps.next(after: 16 * gibibyte) == 17 * gibibyte)
        #expect(steps.previous(before: 17 * gibibyte) == 16 * gibibyte)
        #expect(steps.previous(before: 16 * gibibyte) == 15.5 * gibibyte)
        #expect(steps.previous(before: gibibyte) == 896 * mebibyte)
        #expect(steps.nearest(to: 10.3 * gibibyte) == 10.5 * gibibyte)
    }

    @Test func `from an odd amount, the next steps are round ones`() {
        #expect(Detents.memory(by: mebibyte).next(after: 3000 * mebibyte) == 3 * gibibyte)
        #expect(Detents.memory(by: mebibyte).previous(before: 3000 * mebibyte) == 2816 * mebibyte)
    }

    @Test func `only the other machines that are on have been given something`() {
        func machine(_ id: Int, _ memory: Int64, isOn: Bool = true, node: String = "aris") -> Machine {
            let load = Machine.Load(processor: 0, memory: 0, memoryOnHost: 0, disk: nil, uptime: .zero, received: 0, sent: 0)
            return Machine(
                id: id, node: node, kind: .container, name: "ct\(id)", state: isOn ? .running(load) : .stopped,
                limits: .init(cores: 2, memory: memory, disk: 0), tags: [], lock: nil
            )
        }
        let load = Node.Load(processor: 0, cores: 12, memory: Usage(used: 0, total: 16 << 30), systemDisk: Usage(used: 0, total: 0), uptime: .zero)
        let snapshot = ClusterSnapshot(
            nodes: [Node(id: "aris", state: .online(load)), Node(id: "muet", state: .offline)],
            machines: [machine(100, 1 << 30), machine(108, 8 << 30, isOn: false), machine(109, 4 << 30), machine(110, 2 << 30), machine(200, 9 << 30, node: "muet")],
            storages: []
        )
        let supply = HostSupply(of: .memory, for: machine(110, 2 << 30), in: snapshot)
        #expect(supply.total == 16 * gibibyte)
        #expect(supply.others.map(\.id) == [109, 100])
        #expect(supply.left(after: 2 * gibibyte) == 9 * gibibyte)
        #expect(HostSupply(of: .threads(by: 1), for: machine(110, 0), in: snapshot).others.map(\.amount) == [2, 2])
        // Nobody knows what a host that does not answer has.
        #expect(HostSupply(of: .memory, for: machine(200, 0, node: "muet"), in: snapshot).left(after: 1) == nil)
    }

    @Test func `the edge lands on round amounts and stops with the host`() {
        var part = HostPart(amount: 6, held: 6)
        part.pull(to: 7.6, on: threads, upTo: 12)
        #expect(part.amount == 8)
        part.pull(to: 40, on: threads, upTo: 12)
        #expect(part.amount == 12)
        part.pull(to: -3, on: threads, upTo: 12)
        #expect(part.amount == 1)

        // 15,4 Go is not a round amount.
        var other = HostPart(amount: 8 * gibibyte, held: 0)
        other.pull(to: 15.4 * gibibyte, on: memory, upTo: 15.4 * gibibyte)
        #expect(other.amount == 15 * gibibyte)
    }

    @Test func `a machine has no more threads than its host, but may ask for more memory`() {
        var part = HostPart(amount: 6, held: 6)
        part.give(40, on: threads)
        #expect(part.amount == 12)
        #expect(part.reach(on: threads) == 1...12)

        let pairs = HostSupply(good: .threads(by: 8), total: 12, others: [])
        #expect(pairs.allowed == 8...8)

        var large = HostPart(amount: gibibyte, held: gibibyte)
        large.give(20 * gibibyte, on: memory)
        #expect(large.amount == 20 * gibibyte)
        #expect(large.isNow == false)
        large.give(1, on: memory)
        #expect(large.amount == 16 * mebibyte)
        // A host that does not say what it has still has an end.
        part.give(1e12, on: HostSupply(good: .threads(by: 1), total: nil, others: []))
        #expect(part.amount == 8192)
    }

    @Test func `memory made of huge pages goes by whole pages`() {
        let supply = HostSupply(good: .memory(by: 1 << 30), total: 16 * gibibyte, others: [])
        var part = HostPart(amount: 2 * gibibyte, held: 0)
        part.step(.more, on: supply)
        #expect(part.amount == 3 * gibibyte)
        part.pull(to: 4.6 * gibibyte, on: supply, upTo: 15.4 * gibibyte)
        #expect(part.amount == 5 * gibibyte)
        #expect(supply.good.read("2,4 Go", insteadOf: gibibyte, on: nil) == 2 * gibibyte)
        #expect(supply.allowed.lowerBound == gibibyte)
    }

    @Test func `every letter counts, and starts again from what was there`() {
        let give = { (text: String, origin: HostPart) -> HostPart? in
            memory.good.read(text, insteadOf: origin.amount, on: memory.total).map { read in
                var part = origin
                part.give(read, on: memory)
                return part
            }
        }
        let origin = HostPart(amount: 8 * gibibyte, held: 0, guaranteed: 4 * gibibyte)
        var typing = Typing("8 Go", over: origin)
        typing.type("1", read: give)
        #expect(typing.given.guaranteed == gibibyte)
        typing.type("12", read: give)
        #expect(typing.given == HostPart(amount: 12 * gibibyte, held: 0, guaranteed: 4 * gibibyte))
        typing.type("12 gigots", read: give)
        #expect(typing.given == origin)
        #expect(typing.isRefused)
        // An empty field asks for nothing: no reason to tell anybody off.
        typing.type("", read: give)
        #expect(typing.given == origin)
        #expect(!typing.isRefused)
    }

    @Test func `what is guaranteed stops the edge, and gives way only to a figure`() {
        var part = HostPart(amount: 8 * gibibyte, held: 8 * gibibyte, guaranteed: 4 * gibibyte)
        part.pull(to: gibibyte, on: memory, upTo: 16 * gibibyte)
        #expect(part == HostPart(amount: 4 * gibibyte, held: 8 * gibibyte, guaranteed: 4 * gibibyte))
        part.step(.less, on: memory)
        #expect(part.amount == 4 * gibibyte)
        part.give(2 * gibibyte, on: memory)
        #expect(part == HostPart(amount: 2 * gibibyte, held: 8 * gibibyte, guaranteed: 2 * gibibyte))
        part.guarantee(9 * gibibyte, on: memory)
        #expect(part.guaranteed == 2 * gibibyte)
        // Zero would mean that there is no balloon at all.
        part.give(0, on: memory)
        #expect(part.guaranteed == 16 * mebibyte)
    }

    @Test func `everybody has a place on the bar`() throws {
        let layout = try layout(threads, HostPart(amount: 6, held: 6))
        #expect(layout.pieces == [.init(kind: .kept, stretch: .init(start: 0, end: 594))])
        #expect(layout.free == .init(start: 606, end: 900))
        #expect(layout.neighbours.map(\.name) == ["intranet", "web"])
        #expect(layout.neighbours.map(\.stretch) == [.init(start: 903, end: 1100), .init(start: 1103, end: 1200)])
        #expect(layout.leaving == nil)
        #expect(layout.amount(at: layout.x(of: 7)) == 7)
    }

    @Test func `what is promised twice covers what the others have`() throws {
        let layout = try layout(threads, HostPart(amount: 10, held: 6))
        #expect(layout.pieces.map(\.kind) == [.kept, .excess])
        #expect(layout.pieces.map(\.stretch) == [.init(start: 0, end: 900), .init(start: 903, end: 994)])
        #expect(layout.free == nil)
        // Nothing is left of a name that is half covered.
        #expect(layout.neighbours.map(\.stretch) == [.init(start: 1006, end: 1100), .init(start: 1103, end: 1200)])
    }

    @Test func `what the host may take back is apart, and so is what will be given back`() throws {
        let layout = try layout(memory, HostPart(amount: 8 * gibibyte, held: 10 * gibibyte, guaranteed: 2 * gibibyte), width: 1600)
        #expect(layout.pieces.map(\.kind) == [.kept, .lent])
        #expect(layout.pieces.map(\.stretch) == [.init(start: 0, end: 194), .init(start: 206, end: 794)])
        #expect(layout.leaving == .init(start: 806, end: 1000))
        #expect(layout.free == .init(start: 806, end: 1200))
    }

    @Test func `a machine larger than its host stretches the bar, which stays still while it is pulled`() throws {
        let part = HostPart(amount: 20 * gibibyte, held: 0)
        #expect(try layout(memory, part).span == 20 * gibibyte)
        #expect(try layout(memory, part).marks.first { $0.isEnd }?.x == 960)
        // It is cut where the host stops, right above that mark.
        #expect(try layout(memory, part).pieces.map(\.kind) == [.kept, .excess, .beyond])
        #expect(try layout(memory, part).pieces.last?.stretch == .init(start: 963, end: 1194))
        let pulled = try #require(BarLayout(supply: memory, part: HostPart(amount: gibibyte, held: 0), width: 1200, span: 20 * gibibyte))
        #expect(pulled.span == 20 * gibibyte)
    }

    @Test func `others that already exceed the host leave nothing`() throws {
        let supply = HostSupply(good: .threads(by: 1), total: 4, others: [.init(id: 1, name: "a", amount: 3), .init(id: 2, name: "b", amount: 3)])
        let layout = try layout(supply, HostPart(amount: 2, held: 2))
        #expect(layout.pieces.map(\.kind) == [.excess])
        #expect(layout.neighbours.map(\.name) == ["b"])
    }

    @Test func `when everything is given, this machine touches the others`() throws {
        let layout = try layout(threads, HostPart(amount: 9, held: 9))
        #expect(layout.pieces == [.init(kind: .kept, stretch: .init(start: 0, end: 894))])
        #expect(layout.free == nil)
        #expect(layout.neighbours.first?.stretch == .init(start: 906, end: 1100))
        #expect(threads.left(after: 9) == 0)
    }

    @Test func `machines too thin to be told apart are put together`() throws {
        let others = [.init(id: 1, name: "grande", amount: 32)] + (2...6).map { HostSupply.Share(id: $0, name: "petite\($0)", amount: 1) }
        let layout = try layout(HostSupply(good: .threads(by: 1), total: 128, others: others), HostPart(amount: 4, held: 4))
        #expect(layout.neighbours.map(\.name) == ["grande", "5 autres"])
    }

    @Test func `marks are as many as can be read, and end with the host`() throws {
        let part = HostPart(amount: 6, held: 6)
        #expect(try layout(threads, part, width: 1004).marks.compactMap(\.label) == (0...12).map(String.init))
        let narrow = try layout(threads, part, width: 744).marks
        #expect(narrow.compactMap(\.label) == ["0", "2", "4", "6", "8", "10", "12"])
        #expect(narrow.count == 13)

        // 15 would touch 15,4.
        let host = HostSupply(good: .memory, total: 15.4 * gibibyte, others: [])
        #expect(try layout(host, HostPart(amount: gibibyte, held: 0), width: 1004).marks.compactMap(\.label) == ["0", "2", "4", "6", "8", "10", "12", "14", "15,4\u{00A0}Go"])
    }

    @Test func `what is left is said in the future until the machine runs with it`() {
        #expect(HostGood.threads(by: 1).balance(3, isNow: true) == "Il reste 3\u{00A0}threads")
        #expect(HostGood.threads(by: 1).balance(-1, isNow: false) == "Il manquera 1\u{00A0}thread")
        #expect(HostGood.memory.balance(2.5 * gibibyte, isNow: false) == "Il restera 2,5\u{00A0}Go")
        #expect(HostGood.memory.balance(0, isNow: true) == "Il ne reste rien")
    }
}

struct MemoryTests {
    private func text(_ mebibytes: Int64) -> String {
        let (number, unit) = MemoryText.exact(mebibytes * MemoryText.mebibyte)
        return "\(number) \(unit)"
    }

    @Test func `an amount is written exactly`() {
        #expect([256, 1024, 1536, 2304, 3000, 10_240, 1 << 20].map(text) == ["256 Mo", "1 Go", "1,5 Go", "2,25 Go", "3000 Mo", "10 Go", "1 To"])
    }

    @Test func `an amount is read as people type it`() {
        func read(_ text: String, insteadOf shown: Int64 = 10 << 30) -> Int64? { MemoryText.read(text, insteadOf: shown, on: 16 << 30).map { $0 >> 20 } }
        #expect(["12 Go", "1,5 go", "1.5G", "1536 Mo", "2g", "0", "1\u{00A0}To"].map { read($0) } == [12_288, 1536, 1536, 1536, 2048, 0, 1 << 20])
        #expect(["", "beaucoup", "4 Ko", "-2", "1,2,3 Go", "1e9 Go"].allSatisfy { read($0) == nil })
        // Alone, a number is in the unit it replaces, unless that makes no sense.
        #expect(read("12") == 12_288)
        #expect(read("24") == 24_576)
        #expect(read("2048") == 2048)
        #expect(read("768", insteadOf: 512 << 20) == 768)
        #expect(read("2", insteadOf: 512 << 20) == 2048)
    }

    @Test func `the balloon says two things in one number`() {
        #expect(MemoryPlan(size: 4 << 30, minimum: nil).balloon == .idle)
        #expect(MemoryPlan(size: 4 << 30, minimum: 0).balloon == .absent)
        #expect(MemoryPlan(size: 4 << 30, minimum: 1 << 30).guaranteed == 1 << 30)
        // Proxmox refuses a minimum above the memory itself.
        #expect(MemoryPlan(size: 1 << 30, minimum: 4 << 30).minimum == 1 << 30)

        var plan = MemoryPlan(size: 4 << 30, minimum: 0)
        plan.guarantee(8 << 30)
        #expect(plan.minimum == 4 << 30)
        plan.guarantee(nil)
        #expect(plan.minimum == nil)
        plan.setBalloon(isThere: false)
        #expect(plan.minimum == 0)
    }
}

struct ProcessorTests {
    @Test func `sockets share the total evenly`() {
        var topology = Topology(sockets: 1, cores: 6)
        #expect(topology.splits == [1, 2, 3, 6])
        topology.split(between: 4)
        #expect(topology == Topology(sockets: 1, cores: 6))
        topology.split(between: 2)
        #expect(topology == Topology(sockets: 2, cores: 3))
        topology.give(8)
        #expect(topology == Topology(sockets: 2, cores: 4))
        topology.give(5)
        #expect(topology.total == 6)
    }

    @Test func `no more processors are plugged in than there are`() {
        var topology = Topology(sockets: 1, cores: 8, plugged: 6)
        topology.give(4)
        #expect(topology.plugged == 4)
        topology = Topology(sockets: 1, cores: 8)
        topology.give(4)
        #expect(topology.plugged == nil)
    }

    @Test func `threads are read and written as Proxmox does`() {
        #expect(ThreadSet("0,5,8-11")?.threads == [0, 5, 8, 9, 10, 11])
        #expect(ThreadSet(" 3 , 1-2")?.text == "1-3")
        #expect(ThreadSet("0,5,8-11,9")?.text == "0,5,8-11")
        #expect(ThreadSet("")?.isEmpty == true)
        #expect(ThreadSet().text == "")
        #expect(["a", "1-", "-1", "4-2", "1,,2", "1-2-3", "0-999999999", "1;2"].allSatisfy { ThreadSet($0) == nil })
        var set = ThreadSet("0-3") ?? ThreadSet()
        set.set(1, to: false)
        set.set(4, to: true)
        #expect(set.text == "0,2-4")
    }

    @Test func `threads that cannot be typed any further say why`() {
        #expect([ThreadSet.check("", on: 12), ThreadSet.check("0,5,8-11", on: 12), ThreadSet.check("40", on: nil)] == [.empty, .valid, .valid])
        #expect(["0,", "3-"].map { ThreadSet.check($0, on: 12) } == Array(repeating: .unfinished("Un numéro doit suivre"), count: 2))
        #expect(ThreadSet.check("3-12", on: 12) == .wrong("L’hôte s’arrête au thread 11"))
        #expect(["a", "4-2", "1;2", ",", "1,,"].map { ThreadSet.check($0, on: 12) } == [
            .wrong("Des numéros, par exemple 0,5,8-11"), .wrong("Des numéros, par exemple 0,5,8-11"), .wrong("Des numéros, par exemple 0,5,8-11"),
            .unfinished("Un numéro doit suivre"), .unfinished("Un numéro doit suivre"),
        ])
        // What is there so far already counts.
        #expect(ThreadSet(typing: "0,5,", on: 12)?.threads == [0, 5])
    }

    @Test func `each thread has a cell of its own, in even rows`() {
        #expect(ThreadGrid(count: 12, width: 1004).columns == 12)
        #expect(ThreadGrid(count: 64, width: 1004).columns == 16)
        #expect(ThreadGrid(count: 64, width: 744).columns == 16)
        for count in [4, 12, 24, 128] {
            let grid = ThreadGrid(count: count, width: 744)
            #expect((0..<count).allSatisfy { grid.thread(at: CGPoint(x: grid.frame(of: $0).midX, y: grid.frame(of: $0).midY)) == $0 })
            #expect(Double(grid.frame(of: count - 1).maxY) == grid.height)
            #expect(grid.frame(of: grid.columns - 1).maxX <= 744.001)
        }
        #expect(ThreadGrid(count: 4, width: 1004).thread(at: CGPoint(x: 900, y: 10)) == nil)
        #expect(ThreadGrid(count: 4, width: 1004).thread(at: CGPoint(x: -5, y: 10)) == nil)
    }

    @Test func `a forced flag is on or off, the others are left to the type`() {
        var flags = ForcedFlags(["+aes", "-pcid", "+vmx"])
        #expect([flags["aes"], flags["pcid"], flags["ssbd"]] == [true, false, nil])
        flags["pcid"] = true
        flags["ssbd"] = false
        flags["aes"] = nil
        // In the order they were written, with the one nobody here knows.
        #expect(flags.list == ["+pcid", "+vmx", "-ssbd"])
        #expect(flags.flags.map { $0.known == nil } == [false, true, false])
    }

    @Test func `only what can still be forced is offered, the host's brand first`() {
        let intel = ForcedFlags(["+aes"]).others(for: "Intel Core i5-10500T", version: "8.4.21")
        #expect(intel.map(\.group) == [.speed, .intel, .amd])
        #expect(intel.first?.flags.map(\.rawValue) == ["pdpe1gb", "hv-tlbflush", "hv-evmcs"])
        #expect(ForcedFlags([]).others(for: "AMD Ryzen 7 5800X", version: "9.1.2").map(\.group) == [.speed, .amd, .intel])
        #expect(ForcedFlags([]).others(for: nil, version: "9.1.2").first?.flags.contains(.nesting) == true)
        #expect(ForcedFlags(ProcessorFlag.allCases.map { "+\($0.rawValue)" }).others(for: nil, version: "9.1").isEmpty)
    }

    @Test func `versions are compared by number, not by letter`() {
        #expect([Optional("8.4.21"), "9.1", "9.1.2", "10.0", nil].map { $0.isAtLeast("9.1") } == [false, true, true, true, false])
    }

    @Test func `models are found by family, newest first`() {
        let groups = ProcessorModel.grouped(["host", "kvm64", "EPYC", "EPYC-Rome-v2", "Skylake-Client-IBRS", "Skylake-Server", "Nehalem", "x86-64-v2", "x86-64-v2-AES", "custom-maison"])
        #expect(groups.map(\.family) == [.custom, .generic, .intel, .amd])
        #expect(groups.map { $0.models.map(\.name) } == [
            ["custom-maison"], ["x86-64-v2-AES", "x86-64-v2", "host", "kvm64"], ["Skylake-Server", "Skylake-Client-IBRS", "Nehalem"], ["EPYC-Rome-v2", "EPYC"],
        ])
        #expect(ProcessorModel("Skylake-Client-IBRS").year == 2015)
        #expect(ProcessorModel("pentium3").year == 1999)
    }
}

/// What the two blocks write in the file of a machine.
struct ComputeFileTests {
    private let file = MachineFile()

    private func load(_ options: [String: String]) async {
        let session = ServerSession(name: "test", link: ScriptedLink(configurations: [110: Configuration(options)]))
        await file.load(.sample(id: 110), from: session)
    }

    @Test func `memory is written even when it is the usual one`() async {
        await load(["memory": "4096"])
        // Proxmox does not let a container go without.
        file[.memory] = 512 << 20
        #expect(file["memory"] == "512")
    }

    @Test func `huge pages come with what they need, and leave with it`() async {
        await load(["memory": "10752"])
        file.hugePages = "1024"
        #expect([file["hugepages"], file["numa"], file["memory"]] == ["1024", "1", "11264"])
        file[.keepsHugePages] = true
        file.hugePages = ""
        #expect([file["hugepages"], file["numa"], file["keephugepages"]] == [nil, nil, nil])
        file.hugePages = "any"
        #expect(file.memoryPage == 2 << 20)
    }

    @Test func `NUMA that was there before huge pages stays after them`() async {
        await load(["memory": "4096", "numa": "1"])
        file.hugePages = "2"
        file.hugePages = ""
        #expect(file.edited.isEmpty)
    }

    @Test func `cores are given between the sockets, never more plugged in than there are`() async {
        await load(["sockets": "2", "cores": "4", "vcpus": "6"])
        file.topology.give(4)
        #expect([file["sockets"], file["cores"], file["vcpus"]] == ["2", "2", "4"])
    }

    @Test func `a machine that is off holds nothing`() async {
        await load(["cores": "4"])
        let cores = { (configuration: Configuration) in Double(configuration[.cores] ?? 0) }
        #expect(file.held(by: .sample(id: 110), cores) == 4)
        #expect(file.held(by: .sample(id: 110, load: nil), cores) == 0)
    }
}

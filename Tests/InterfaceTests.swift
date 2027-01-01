import ProxmoxKit
import Testing
@testable import Trame

struct InterfaceTests {
    @Test(arguments: [
        Place(server: "aris", subject: .server), Place(server: "aris", subject: .machine(109)),
        Place(server: "aris", subject: .storage("aris/local")), Place(server: "aris", subject: .tasks),
    ])
    func `the last place is found again`(place: Place) {
        #expect(Place(rawValue: place.rawValue) == place)
    }

    @Test func `a place that makes no sense is the server itself`() {
        #expect(Place(rawValue: "aris/machine/cent-neuf") == Place(server: "aris", subject: .server))
        #expect(Place(rawValue: "") == nil)
    }

    @Test func `the arrows go through the rows that show, and keep the section from one machine to the next`() {
        let snapshot = ClusterSnapshot(nodes: [], machines: [.sample(id: 1), .sample(id: 2)], storages: [])
        let stops = Stop.all(in: snapshot, open: .machine(1), showsMachines: true, showsStorages: true)
        #expect(stops.first == Stop(.server))
        #expect(stops[1] == Stop(.machine(1), .summary))
        #expect(stops[MachineTab.allCases.count] == Stop(.machine(1), MachineTab.allCases.last))
        #expect(stops.suffix(2) == [Stop(.machine(2)), Stop(.tasks)])
        #expect(Stop.all(in: snapshot, open: .server, showsMachines: false, showsStorages: true) == [Stop(.server), Stop(.tasks)])
    }

    @Test func `a change is marked on the section that holds it`() {
        #expect(MachineTab.section(of: "description", in: .container) == .summary)
        #expect(MachineTab.section(of: "onboot", in: .virtualMachine) == .options)
        #expect(["cores", "net0", "scsi1", "vga"].allSatisfy { MachineTab.section(of: $0, in: .virtualMachine) == .hardware })
    }

    @Test func `amounts`() {
        #expect(Amount.text(8_955_846_250, of: 10_737_418_240) == "8,3 / 10\u{00A0}Go")
        #expect(Amount.text(26_501_120, of: 268_435_456) == "25,3 / 256\u{00A0}Mo")
        #expect(Amount.perSecond(95.4) == "95\u{00A0}o/s")
        #expect(Amount.percent(0.0468) == "4,7\u{00A0}%")
        #expect(Amount.percent(0.472) == "47\u{00A0}%")
    }

    @Test func `a number counts when it is allowed, and an empty field sets none`() {
        let vlan = NumberRule(range: 1...4094, isWhole: true)
        #expect(vlan.read(" 42 ") == 42)
        #expect(vlan.read("") == .some(nil))
        #expect(["7720", "0", "4,5", "-3", "1e3", "douze"].allSatisfy { vlan.read($0) == nil })
        let limit = NumberRule(range: 0...128)
        #expect(limit.read("2,5") == 2.5)
        #expect(limit.read("2.") == 2)
        #expect(limit.write(2.5) == "2,5")
        #expect(limit.write(1500) == "1500")
        #expect(limit.write(nil) == "")
        // On the way to another size, nothing yet.
        #expect(NumberRule(range: 81...500, isWhole: true, canBeEmpty: false).read("") == nil)
    }

    @Test func `machines sort by what is under the heading`() {
        let off = Machine.sample(id: 1, name: "b", load: nil)
        let on = Machine.sample(id: 2, name: "a")
        #expect(MachineColumn.reference.compare(off, on, addresses: [:]) == .orderedAscending)
        #expect(MachineColumn.memory.compare(off, on, addresses: [:]) == .orderedAscending)
        // Without an address, last.
        #expect(MachineColumn.address.compare(off, on, addresses: [2: ["192.168.1.9"]]) == .orderedDescending)
    }

    @Test(arguments: [("nas", "de nas"), ("essai", "d’essai"), ("Échange", "d’Échange"), ("home-lab", "de home-lab"), ("", "de ")]) func `a name is said after de as in French`(name: String, said: String) {
        #expect(name.withDe == said)
    }
}

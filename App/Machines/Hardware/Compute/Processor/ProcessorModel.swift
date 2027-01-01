import Foundation

/// A type of processor a virtual machine can believe it has: `host`, `x86-64-v3`, `Skylake-Client-IBRS`.
nonisolated struct ProcessorModel: Hashable, Identifiable, Sendable {
    /// As Proxmox writes it.
    let name: String
    let family: Family
    /// When the first processors of this kind were sold: the newer, the more it can do, and the fewer servers can run it.
    let year: Int?

    enum Family: CaseIterable, Sendable {
        case custom, generic, intel, amd

        var title: String {
            switch self {
            case .custom: "Les vôtres"
            case .generic: "Sans marque"
            case .intel: "Intel"
            case .amd: "AMD"
            }
        }
    }

    var id: String { name }

    init(_ name: String) {
        self.name = name
        if name.hasPrefix("custom-") {
            (family, year) = (.custom, nil)
        } else if let known = Self.generations.first(where: { name == $0.name || name.hasPrefix($0.name + "-") }) {
            (family, year) = (known.family, known.year)
        } else {
            (family, year) = (.generic, nil)
        }
    }

    /// By family, newest first.
    static func grouped(_ names: [String]) -> [(family: Family, models: [ProcessorModel])] {
        let models = Dictionary(grouping: names.map(ProcessorModel.init), by: \.family)
        return Family.allCases.compactMap { family in
            guard let models = models[family] else { return nil }
            return (family, models.sorted { left, right in
                left.year == right.year ? left.name.localizedStandardCompare(right.name) == .orderedAscending : (left.year ?? 0) > (right.year ?? 0)
            })
        }
    }

    /// The most precise names first: `x86-64-v2-AES` is not `x86-64-v2`.
    private static let generations: [(name: String, family: Family, year: Int)] = [
        ("x86-64-v4", .generic, 2017), ("x86-64-v3", .generic, 2013), ("x86-64-v2-AES", .generic, 2010), ("x86-64-v2", .generic, 2008),
        ("GraniteRapids", .intel, 2024), ("SierraForest", .intel, 2024), ("SapphireRapids", .intel, 2023), ("Icelake-Server", .intel, 2021),
        ("Cooperlake", .intel, 2020), ("Icelake-Client", .intel, 2019), ("Cascadelake-Server", .intel, 2019), ("Skylake-Server", .intel, 2017),
        ("KnightsMill", .intel, 2017), ("Skylake-Client", .intel, 2015), ("Broadwell", .intel, 2014), ("Haswell", .intel, 2013),
        ("IvyBridge", .intel, 2012), ("SandyBridge", .intel, 2011), ("Westmere", .intel, 2010), ("Nehalem", .intel, 2008), ("Penryn", .intel, 2007),
        ("Conroe", .intel, 2006), ("core2duo", .intel, 2006), ("coreduo", .intel, 2006), ("pentium3", .intel, 1999), ("pentium2", .intel, 1997),
        ("pentium", .intel, 1993), ("486", .intel, 1989),
        ("EPYC-Turin", .amd, 2024), ("EPYC-Genoa", .amd, 2022), ("EPYC-Milan", .amd, 2021), ("EPYC-Rome", .amd, 2019), ("EPYC", .amd, 2017),
        ("Opteron_G5", .amd, 2012), ("Opteron_G4", .amd, 2011), ("Opteron_G3", .amd, 2007), ("Opteron_G2", .amd, 2006), ("Opteron_G1", .amd, 2003),
        ("phenom", .amd, 2007), ("athlon", .amd, 1999),
    ]
}

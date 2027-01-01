import Foundation
import ProxmoxKit

/// What a setting is at, when a few words are enough to say it.
nonisolated enum PresentValue {
    static func text(of entry: OptionEntry, in configuration: Configuration) -> String? {
        readers[entry.id]?(configuration)
    }

    /// `nil` for what is not set, or takes more than a few words.
    static func words<Value>(for value: Value) -> String? {
        switch value {
        case let flag as Bool: flag ? "Activé" : "Désactivé"
        // Every amount in a configuration is a memory, and none of it is a way to turn something off.
        case let bytes as Int64: bytes == 0 ? nil : Amount.text(bytes)
        case let count as Int: String(count)
        case let number as Double: Amount.number(number)
        case let list as [String]: words(for: list.joined(separator: ", "))
        case let text as String: text.isEmpty || text.count > 28 || text.contains("\n") ? nil : text
        default: nil
        }
    }

    // An entry forgets the type of its setting, so those worth a value are named again here: those the page shows with the same words, whatever
    // the rest is set to. « Conteneur privilégié » is the contrary of its setting, and a cloud-init file can replace a password.
    private static let readers: [OptionEntry.ID: @Sendable (Configuration) -> String?] = {
        var readers: [OptionEntry.ID: @Sendable (Configuration) -> String?] = [:]
        func add<Value>(_ settings: Setting<Value>...) {
            for setting in settings { readers[setting.id] = { words(for: $0[setting]) } }
        }
        add(
            Setting<Bool>.startsAtBoot, .isProtected, .usesGuestAgent, .mayReboot, .hasTablet, .hasACPI, .usesKVM, .startsFrozen, .fixesTimeDrift,
            .sharesFoldersOverSpice, .hasNUMA, .mergesMemory, .hidesHypervisor
        )
        add(Setting<Bool>.allowsNesting, .allowsKeyctl, .allowsFUSE, .allowsDeviceNodes, .hasConsole, .logsMore)
        add(Setting<Int>.sockets, .terminalCount)
        add(Setting<Int?>.cores, .processorWeight, .startupOrder)
        add(Setting<Int64>.memory, .swap)
        add(Setting<Int64?>.minimumMemory)
        add(Setting<[String]>.tags, .bootDevices)
        add(
            Setting<String>.name(of: .container), .name(of: .virtualMachine), .nameserver, .searchDomain, .architecture, .processorModel, .processorAffinity,
            .chipset, .stateStorage, .cloudInitUser
        )
        return readers
    }()
}

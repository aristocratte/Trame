/// The beginning of the conversation: which version is spoken, who is there, how large the screen is.
struct Greeting {
    let width: Int
    let height: Int
    let isQEMU: Bool

    init(from wire: Wire, answers: Outbox, password: String) async throws {
        let version = try await Version(from: wire)
        answers.post(.raw(version.bytes))

        let signIn = try await SignIn(from: wire, version: version, answers: answers)
        if signIn == .password {
            let challenge = try await wire.read(16, Array.init)
            answers.post(.raw(passwordAnswer(password, to: challenge)))
        }
        // The first versions have nothing to say when they asked for nothing.
        if signIn == .password || version == .eight, try await wire.u32() != 0 {
            throw version == .eight ? await Fault.refused(by: wire) : Fault.refused("")
        }

        // The others already watching this machine stay: 0 would throw them out.
        answers.post(.raw([1]))
        (width, height) = (try await wire.u16(), try await wire.u16())
        // Its own way of writing pixels, that it is about to be asked to change.
        try await wire.skip(16)
        isQEMU = try await wire.words().hasPrefix("QEMU")
    }
}

/// The three versions of the protocol. The later ones only differ in how a refusal is said.
private enum Version: Int {
    case three = 3
    case seven = 7
    case eight = 8

    var bytes: [UInt8] { Array("RFB 003.00\(rawValue)\n".utf8) }

    /// `RFB 003.008` and a line feed. Some say 3.889 or 5.000, and mean the last one.
    init(from wire: Wire) async throws {
        let words = String(decoding: try await wire.read(12, Array.init), as: UTF8.self)
        guard let match = words.wholeMatch(of: /RFB ([0-9]{3})\.([0-9]{3})\n/), let major = Int(match.1), let minor = Int(match.2), major >= 3 else {
            throw Fault.notAScreen
        }
        self = major > 3 || minor >= 8 ? .eight : minor == 7 ? .seven : .three
    }
}

private enum SignIn: UInt32 {
    case open = 1
    case password = 2

    init(from wire: Wire, version: Version, answers: Outbox) async throws {
        var offered: [UInt32] = []
        if version == .three {
            // The machine decides alone.
            offered = [try await wire.u32()]
            if offered == [0] { offered = [] }
        } else {
            offered = try await wire.read(Int(wire.u8())) { $0.map(UInt32.init) }
        }
        guard !offered.isEmpty else { throw await Fault.refused(by: wire) }
        guard let chosen = offered.compactMap(SignIn.init).first else { throw Fault.unknownSignIn(offered) }
        if version != .three { answers.post(.raw([UInt8(chosen.rawValue)])) }
        self = chosen
    }
}

extension Fault {
    /// The machine says why, when it stays long enough.
    fileprivate static func refused(by wire: Wire) async -> Fault { refused((try? await wire.words()) ?? "") }
}

extension Wire {
    /// A length, then as many bytes of text. Kept to what can be read in one look, without what would break a line.
    fileprivate func words() async throws -> String {
        let count = Int(try await u32())
        guard count <= Limit.words else { throw Fault.nonsense("un texte de \(count) octets") }
        let text = String(decoding: try await read(count, Array.init), as: UTF8.self)
        return String(text.prefix(200).filter { !$0.unicodeScalars.contains { $0.properties.generalCategory == .control } })
    }
}

import Foundation
import Testing
@testable import RemoteScreenKit

/// A VNC server in memory. It says what a test gives it, and a test reads what it hears.
final class TestMachine {
    let output: AsyncThrowingStream<Data, any Error>
    /// What the client is given to send with.
    let hear: @Sendable (Data) async throws -> Void
    private let mouth: AsyncThrowingStream<Data, any Error>.Continuation
    private let ear: Wire

    init() {
        (output, mouth) = AsyncThrowingStream.makeStream()
        let (heard, hearing) = AsyncThrowingStream<Data, any Error>.makeStream()
        ear = Wire(heard)
        hear = { hearing.yield($0) }
    }

    func say(_ bytes: [UInt8]) { mouth.yield(Data(bytes)) }
    func hangUp() { mouth.finish() }
    func breakLine(_ error: any Error) { mouth.finish(throwing: error) }

    /// Waits for as many bytes as `expected` has, and compares.
    func expect(_ expected: [UInt8], _ what: Comment? = nil, at place: SourceLocation = #_sourceLocation) async throws {
        #expect(try await ear.read(expected.count, Array.init) == expected, what, sourceLocation: place)
    }

    /// Lets the client in without a password, down to the first picture it asks for.
    func letIn(width: Int = 64, height: Int = 48, name: String = "QEMU (essai)") async throws {
        say(Speech.version + [1, 1])
        try await expect(Speech.version + [1], "la version, puis l’entrée libre")
        say(UInt32(0).wire)
        try await expect([1], "les autres qui regardent restent")
        say(Speech.size(width: width, height: height, name: name))
        try await expect(ClientMessage.pixelFormat.bytes + ClientMessage.encodings.bytes)
        try await expect(ClientMessage.look(width: width, height: height, onlyChanges: false).bytes)
    }
}

extension RemoteScreen {
    func start(with machine: TestMachine, password: String = "") -> Task<Void, Never> {
        let (output, hear) = (machine.output, machine.hear)
        return Task { await run(output: output, password: password, send: hear) }
    }
}

import Foundation
@testable import RemoteScreenKit

/// What a client makes of a speech that is already over.
struct Played {
    let scene: Stage.Scene
    let said: [ClientMessage]
    /// `nil` when the machine just hung up.
    let fault: Fault?

    /// `cuts` are the places where the line breaks the speech into pieces.
    init(_ speech: [UInt8], cuts: [Int] = []) async {
        let (output, mouth) = AsyncThrowingStream<Data, any Error>.makeStream()
        let edges = [0] + cuts + [speech.count]
        for (start, end) in zip(edges, edges.dropFirst()) { mouth.yield(Data(speech[start..<end])) }
        mouth.finish()

        let outbox = Outbox(), stage = Stage()
        do { try await Conversation(output: output, password: "", outbox: outbox, stage: stage).hold() } catch { fault = error as? Fault }
        (scene, said) = (stage.take(), outbox.takeAll())
    }

    var picture: Sample? { scene.picture?.sample }
    var questions: [ClientMessage] { said.filter { if case .look = $0 { true } else { false } } }
}

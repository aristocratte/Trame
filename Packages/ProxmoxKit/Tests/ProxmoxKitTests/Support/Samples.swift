import Foundation
import Testing
@testable import ProxmoxKit

extension APIToken {
    static let sample = try! APIToken(id: "root@pam!trame", secret: "0b0b1c5e-7c7e-4f0a-9d43-2f6f8e1f4a11")
}

extension Machine {
    static func sample(_ kind: Kind, id: Int = 109, isRunning: Bool = true) -> Machine {
        let load = Load(processor: 0.1, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(60), received: 0, sent: 0)
        return Machine(
            id: id, node: "pve", kind: kind, name: "web", state: isRunning ? .running(load) : .stopped,
            limits: Limits(cores: 2, memory: 2, disk: 2), tags: [], lock: nil
        )
    }
}

extension Payload {
    /// What a successful answer holds under `data`.
    init(data json: String, path: String = "/test") throws {
        self = try #require(try Payload(answer: Data(#"{"success":1,"data":\#(json)}"#.utf8), to: path))
    }
}

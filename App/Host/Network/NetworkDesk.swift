import Observation
import ProxmoxKit
import SwiftUI

/// The network of one host, and who is plugged into what.
@Observable
final class NetworkDesk {
    /// A machine on a bridge.
    struct Guest: Identifiable, Hashable {
        let machine: Machine
        let card: NetworkCard

        var id: String { "\(machine.id) \(card.id)" }
    }

    private(set) var network: Reading<HostNetwork> = .pending
    /// By the name of the bridge.
    private(set) var guests: [String: [Guest]] = [:]
    private(set) var isApplying = false
    var refusal: String?
    private let (session, node): (ServerSession, Node.ID)

    init(_ session: ServerSession, node: Node.ID) { (self.session, self.node) = (session, node) }

    func load() async {
        do throws(ProxmoxError) { network = .ready(try await session.link.parts.network.network(of: node)) } catch .cancelled { return } catch {
            if network.value == nil { network = .failed(error.explanation) } else { refusal = error.explanation }
        }
        var found: [String: [Guest]] = [:]
        for machine in session.snapshot?.machines ?? [] where machine.node == node {
            guard let setup = try? await session.link.setup(of: machine) else { continue }
            for card in setup.next.networkCards(in: machine.kind) { found[card.bridge ?? "", default: []].append(Guest(machine: machine, card: card)) }
        }
        guests = found
    }

    func ask(_ request: @escaping (any HostNetworkLink) async throws(ProxmoxError) -> Void) {
        refusal = nil
        Task {
            do throws(ProxmoxError) { try await request(session.link.parts.network) } catch { withAnimation(Motion.state) { refusal = error.explanation } }
            await load()
        }
    }

    /// The line may break while it is done: the server goes on without us, and answers again afterwards.
    func apply() {
        (refusal, isApplying) = (nil, true)
        Task {
            do throws(ProxmoxError) { try await session.end(of: session.link.parts.network.applyNetwork(of: node)) } catch { refusal = error.explanation }
            isApplying = false
            await load()
        }
    }
}

import ProxmoxKit

/// A way to have a machine that is not there yet: what to ask of the server, and how the machine is shown meanwhile.
nonisolated protocol MachineRecipe: Sendable {
    /// As it will be, under the number it will have.
    var machine: Machine { get }
    /// What the server does then: `Création`.
    var title: String { get }
    /// Its task, as Proxmox calls it after `vz` or `qm`: `create`.
    var taskKind: String { get }
    /// What it is made from, when the server may have to fetch it first.
    var system: SystemSource? { get }
    /// Proxmox starts it by itself once it is made.
    var startsAfter: Bool { get }

    /// The same, under another number.
    func numbered(_ id: Machine.ID) -> Self
    /// Returns once Proxmox has started, with the task that does it.
    func ask(_ link: any ServerLink) async throws(ProxmoxError) -> TaskID
}

/// A machine that was filled in, from its first option to its last.
nonisolated struct OrderRecipe: MachineRecipe {
    private let order: MachineOrder
    private let limits: Machine.Limits
    let system: SystemSource?
    let title = "Création"
    let taskKind = "create"

    init(_ order: MachineOrder, limits: Machine.Limits, from system: SystemSource?) {
        (self.order, self.limits, self.system) = (order, limits, system)
    }

    var startsAfter: Bool { order.startsAfter }

    var machine: Machine {
        Machine(
            id: order.id, node: order.node, kind: order.kind, name: order.configuration[.name(of: order.kind)], state: .stopped, limits: limits,
            tags: order.configuration[.tags], lock: nil
        )
    }

    func numbered(_ id: Machine.ID) -> OrderRecipe {
        let order = MachineOrder(id: id, node: order.node, base: order.base, configuration: order.configuration, startsAfter: order.startsAfter)
        return OrderRecipe(order, limits: limits, from: system)
    }

    func ask(_ link: any ServerLink) async throws(ProxmoxError) -> TaskID { try await link.create(order) }
}

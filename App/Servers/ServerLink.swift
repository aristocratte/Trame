import Foundation
import ProxmoxKit

/// What the app needs from a server. `ProxmoxClient` is the real one.
nonisolated protocol ServerLink: Sendable {
    /// When the figures were taken, for a copy that does not talk to its server.
    var recordedAt: Date? { get }
    /// What is about the server itself.
    var parts: ServerParts { get }

    func snapshot() async throws(ProxmoxError) -> ClusterSnapshot
    func details(of node: Node.ID) async throws(ProxmoxError) -> NodeDetails
    func offer(of node: Node.ID) async throws(ProxmoxError) -> HostOffer
    func nextMachineID() async throws(ProxmoxError) -> Machine.ID

    func create(_ order: MachineOrder) async throws(ProxmoxError) -> TaskID
    /// Those Proxmox knows where to fetch.
    func containerTemplates(for node: Node.ID) async throws(ProxmoxError) -> [ContainerTemplate]
    func remoteFile(at address: URL, seenFrom node: Node.ID) async throws(ProxmoxError) -> RemoteFile
    func fetch(_ download: SystemDownload, to storage: Storage) async throws(ProxmoxError) -> TaskID

    func setup(of machine: Machine) async throws(ProxmoxError) -> MachineSetup
    func apply(_ change: ConfigurationChange, to machine: Machine, digest: String) async throws(ProxmoxError) -> TaskID?
    func regenerateCloudInit(of machine: Machine) async throws(ProxmoxError)
    func addresses(of machine: Machine) async throws(ProxmoxError) -> [String]
    func history(of machine: Machine, over span: HistorySpan) async throws(ProxmoxError) -> [UsageSample]
    func launch(_ job: MachineJob, on machine: Machine) async throws(ProxmoxError) -> TaskID

    func terminal(of machine: Machine) async throws(ProxmoxError) -> any TerminalLine
    /// Of a virtual machine only.
    func screen(of machine: Machine) async throws(ProxmoxError) -> any ScreenLine

    func snapshots(of machine: Machine) async throws(ProxmoxError) -> [Snapshot]
    func write(notes: String, on snapshot: Snapshot.ID, of machine: Machine) async throws(ProxmoxError)

    func volumes(on storage: Storage) async throws(ProxmoxError) -> [Volume]
    /// The whole of them: a list of volumes only gives their first line.
    func notes(on volume: Volume.ID, of storage: Storage) async throws(ProxmoxError) -> String
    func write(notes: String, on volume: Volume.ID, of storage: Storage) async throws(ProxmoxError)
    func protect(_ volume: Volume.ID, _ isProtected: Bool, on storage: Storage) async throws(ProxmoxError)
    func configuration(in backup: Volume.ID, on node: Node.ID) async throws(ProxmoxError) -> String
    func delete(_ volume: Volume.ID, from storage: Storage) async throws(ProxmoxError) -> TaskID

    func firewallMacros() async throws(ProxmoxError) -> [FirewallMacro]

    func grants(on machine: Machine) async throws(ProxmoxError) -> [AccessGrant]
    func give(_ role: String, to holder: AccessHolder, on machine: Machine) async throws(ProxmoxError)
    func revoke(_ grant: AccessGrant) async throws(ProxmoxError)
    func accessDirectory() async throws(ProxmoxError) -> AccessDirectory

    func tasks(of machine: Machine) async throws(ProxmoxError) -> [TaskRecord]
    func recentTasks() async throws(ProxmoxError) -> [TaskRecord]
    func log(of task: TaskID) async throws(ProxmoxError) -> [String]
    func outcome(of task: TaskID) async throws(ProxmoxError) -> TaskOutcome
    /// Ends it before it is over.
    func interrupt(_ task: TaskID) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: ServerLink {
    var recordedAt: Date? { nil }
}

nonisolated extension ProxmoxError {
    var explanation: String {
        switch self {
        case .unreachable(let reason): "Le serveur ne répond pas. \(reason)"
        case .untrustedCertificate: "Le certificat du serveur a changé."
        case .notProxmox: "Cette adresse n’est pas un serveur Proxmox VE."
        case .signInRefused: "Identifiants refusés."
        case .forbidden(let message): "Droit manquant : \(message)"
        case .rootOnly(let message): "Proxmox le réserve à root, avec son mot de passe : \(message)"
        case .rejected(let message): message
        case .unexpectedResponse(let detail): "Réponse inattendue de Proxmox : \(detail)"
        case .cancelled: "Annulé."
        }
    }
}

import Foundation

/// The terminal Proxmox runs for us on the host, `qm terminal` or `lxc-console`, at the other end of a WebSocket.
struct SocketTerminal: TerminalLine {
    let output: AsyncThrowingStream<Data, any Error>
    private let socket: WebSocket

    init(_ socket: WebSocket) {
        self.socket = socket
        output = socket.output
    }

    func type(_ data: Data) async throws(ProxmoxError) {
        guard !data.isEmpty else { return }
        try await socket.send(TerminalMessage.typed(data).bytes)
    }

    func resize(columns: Int, rows: Int) async throws(ProxmoxError) {
        // A view has no room for a moment while a window takes shape. Proxmox counts up to 65535, then starts again from 0.
        guard columns > 0, rows > 0 else { return }
        let limit = Int(UInt16.max)
        try await socket.send(TerminalMessage.size(columns: min(columns, limit), rows: min(rows, limit)).bytes)
    }

    func close() { socket.close() }
}

extension ProxmoxClient {
    /// Opens the serial port of a virtual machine, or the login of a container. Needs the VM.Console privilege.
    public func terminal(of machine: Machine) async throws(ProxmoxError) -> any TerminalLine {
        try await terminal(of: machine, on: ContinuousClock())
    }

    func terminal(of machine: Machine, on clock: any Clock<Duration>) async throws(ProxmoxError) -> any TerminalLine {
        let status = try await statusForConsole(of: machine)
        if machine.kind == .virtualMachine, try status["serial"].decodeIfPresent() != true {
            throw .rejected("This virtual machine has no serial port.")
        }
        return try await openTerminal(at: machine.path, on: clock)
    }

    /// The shell of a host, or a program that Proxmox runs there. As root, who does not have to log in: a token would.
    public func shell(of node: Node.ID, running program: HostProgram = .shell) async throws(ProxmoxError) -> any TerminalLine {
        let root = ProxmoxClient(api: try await api.actingAsRoot(for: "The shell of \(node) is only open to root."))
        return try await root.openTerminal(["cmd": program.rawValue], at: ["nodes", node], on: ContinuousClock())
    }

    private func openTerminal(_ parameters: Parameters = [:], at path: [String], on clock: any Clock<Duration>) async throws(ProxmoxError) -> any TerminalLine {
        let (socket, _) = try await openConsole("termproxy", parameters, at: path, on: clock) { socket, pass throws(ProxmoxError) in
            try await socket.send(TerminalMessage.greeting(pass).bytes)
            var answer = Data()
            while answer.count < 2 {
                guard let more = try await socket.receive() else {
                    // It hangs up without a word on whoever it does not accept.
                    throw .rejected("Proxmox turned the terminal down. Before versions 8.4.19 and 9.1.9 it takes no API token there.")
                }
                answer += more
            }
            guard answer.prefix(2) == Data("OK".utf8) else { throw .unexpectedResponse("termproxy: expected OK") }
            socket.putBack(answer.dropFirst(2))
        }
        socket.remind(every: .seconds(30), on: clock, with: TerminalMessage.stillHere.bytes)
        return SocketTerminal(socket)
    }
}

/// What Proxmox runs in the terminal of a host.
public enum HostProgram: String, Hashable, Sendable {
    case shell = "login"
    /// Installs the updates, and asks what has to be asked.
    case upgrade
}

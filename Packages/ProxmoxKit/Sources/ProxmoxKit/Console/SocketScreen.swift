import Foundation

/// The VNC server of a virtual machine at the other end of a WebSocket. Its bytes go through as they are.
struct SocketScreen: ScreenLine {
    let password: String
    let output: AsyncThrowingStream<Data, any Error>
    private let socket: WebSocket

    init(_ socket: WebSocket, password: String) {
        self.socket = socket
        self.password = password
        output = socket.output
    }

    func send(_ data: Data) async throws(ProxmoxError) { try await socket.send(data) }

    func close() { socket.close() }
}

extension SocketScreen: Concealed {
    var description: String { "screen" }
}

extension ProxmoxClient {
    /// Opens the screen of a virtual machine. Needs the VM.Console privilege.
    public func screen(of machine: Machine) async throws(ProxmoxError) -> any ScreenLine {
        try await screen(of: machine, on: ContinuousClock())
    }

    func screen(of machine: Machine, on clock: any Clock<Duration>) async throws(ProxmoxError) -> any ScreenLine {
        guard machine.kind == .virtualMachine else { throw .rejected("Only a virtual machine has a screen.") }
        _ = try await statusForConsole(of: machine)
        // Without `websocket`, that port of the host expects TLS.
        let (socket, pass) = try await openConsole("vncproxy", ["websocket": "1"], at: machine.path, on: clock) { socket, _ throws(ProxmoxError) in
            // A VNC server speaks first. When there is none, the host hangs up instead.
            guard let first = try await socket.receive() else { throw .rejected("This virtual machine has no screen to show.") }
            socket.putBack(first)
        }
        socket.remind(every: .seconds(30), on: clock)
        return SocketScreen(socket, password: pass.screenPassword)
    }
}

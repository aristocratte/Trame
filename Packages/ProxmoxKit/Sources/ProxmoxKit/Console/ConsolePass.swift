/// What Proxmox hands out for one console: a port of the host that waits 10 seconds for somebody, and the ticket that opens it, good for 40.
struct ConsolePass {
    /// Whom the ticket was made for, an account or one of its tokens: `root@pam!trame`. It opens nothing to anybody else.
    let user: String
    let ticket: String
    fileprivate let port: Int
    private let password: String?

    init(_ answer: Payload) throws(ProxmoxError) {
        user = try answer["user"].decode()
        ticket = try answer["ticket"].decode()
        port = try answer["port"].decode()
        password = try answer["password"].decodeIfPresent()
    }

    /// VNC compares eight characters. Before 8.4.19 and 9.1.9 Proxmox made none for it, and they were the first of the ticket.
    var screenPassword: String { String((password ?? ticket).prefix(8)) }
}

extension ConsolePass: Concealed {
    var description: String { "console of \(user) on port \(port)" }
}

extension ProxmoxClient {
    /// How a machine is right now, provided that it is on.
    ///
    /// Proxmox also gives a console to a machine that is off: it hangs up a second later without a word, and leaves a failed task in the log.
    func statusForConsole(of machine: Machine) async throws(ProxmoxError) -> Payload {
        let status = try await api.call(.get, machine.path + ["status", "current"])
        guard try status["status"].decode() == "running" else { throw .rejected("The machine is off.") }
        return status
    }

    /// Asks a machine or a host for a console with `command`, and connects to it. It is open once `greeting` is over.
    func openConsole(
        _ command: String, _ parameters: Parameters = [:], at path: [String], on clock: any Clock<Duration>,
        greeting: (WebSocket, ConsolePass) async throws(ProxmoxError) -> Void
    ) async throws(ProxmoxError) -> (WebSocket, ConsolePass) {
        let pass = try ConsolePass(await api.call(.post, path + [command], parameters))
        let socket = try api.webSocket(path + ["vncwebsocket"], ["port": String(pass.port), "vncticket": pass.ticket])
        do throws(ProxmoxError) {
            // When nobody is behind the port any more, Proxmox never answers.
            try await socket.open(within: .seconds(15), on: clock) { () throws(ProxmoxError) in try await greeting(socket, pass) }
        } catch .signInRefused {
            // The account was good enough for the pass a moment ago.
            throw .rejected("The console has expired. Open it again.")
        }
        return (socket, pass)
    }
}

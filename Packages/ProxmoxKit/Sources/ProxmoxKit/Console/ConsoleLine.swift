import Foundation

/// The text console of a machine: the serial port of a virtual machine, the login of a container. It is 80 columns by 20 rows until somebody says otherwise.
public protocol TerminalLine: Sendable {
    /// What there is to show, as it comes. Ends when the machine hangs up, throws a `ProxmoxError` when the line breaks.
    ///
    /// For one reader. The line closes when it is cancelled, and nothing more is taken from the machine while it is busy.
    var output: AsyncThrowingStream<Data, any Error> { get }
    /// Arrives whole, whoever else is typing. Texts arrive in the order of the calls when each one waits for the one before.
    func type(_ data: Data) async throws(ProxmoxError)
    /// Does nothing when there is no room for a single character.
    func resize(columns: Int, rows: Int) async throws(ProxmoxError)
    /// At any moment, and as often as one likes. `output` then ends as if the machine had hung up.
    func close()
}

/// The screen of a virtual machine, its keyboard and its pointer: a VNC conversation, that Proxmox carries without reading it.
public protocol ScreenLine: Sendable {
    /// What the VNC server asks for before it shows anything. Good for 30 seconds.
    var password: String { get }
    /// Everything the VNC server says, from its first word. Ends when the machine hangs up, throws a `ProxmoxError` when the line breaks.
    ///
    /// For one reader. The line closes when it is cancelled, and nothing more is taken from the machine while it is busy.
    var output: AsyncThrowingStream<Data, any Error> { get }
    /// Arrives whole. The host hangs up on a conversation where nobody has said anything for a quarter of an hour, so a screen that stays still needs a word now and then.
    func send(_ data: Data) async throws(ProxmoxError)
    /// At any moment, and as often as one likes. `output` then ends as if the machine had hung up.
    func close()
}

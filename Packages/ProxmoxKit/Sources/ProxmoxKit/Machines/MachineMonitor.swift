import Foundation


extension ProxmoxClient {
    /// What QEMU answers to a command of its monitor: `info status`. It says so itself when it does not know it.
    public func monitor(_ command: String, of machine: Machine) async throws(ProxmoxError) -> String {
        let answer: String? = try await api.call(.post, machine.path + ["monitor"], ["command": command]).decodeIfPresent()
        return (answer ?? "").replacing("\r\n", with: "\n").trimmingCharacters(in: .newlines)
    }
}

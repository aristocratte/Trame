extension ProxmoxClient {
    /// Deletes a token such as `root@pam!trame`, the one the client itself uses included: nothing more can be read with it afterwards.
    ///
    /// A token only counts as its user when that user may manage accounts. Recent versions also keep the tokens of `root@pam` to the password of root.
    public func delete(token id: String) async throws(ProxmoxError) {
        // Neither a realm nor the name of a token can hold a `!`, so the last one is the separator.
        guard let separator = id.lastIndex(of: "!") else { throw .rejected("\(id): not a token") }
        let (user, name) = (String(id[..<separator]), String(id[id.index(after: separator)...]))
        try await api.call(.delete, ["access", "users", user, "token", name])
    }
}

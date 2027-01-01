import Foundation

/// Why something cannot be changed from here: somebody would be out, with nobody left to let him in again.
public enum Lockout: Hashable, Sendable {
    /// What the app itself enters with would stop working.
    case ownToken
    /// The account it enters for would stop working.
    case ownAccount
    /// It would still enter, and could no longer change anything.
    case ownRights
    /// Nobody could change anything any more.
    case lastAdministrator
    /// `root@pam`: Proxmox needs him, and makes him again without his second factor when he is deleted.
    case root
}

extension UserID {
    /// The account every Proxmox has. It can do everything, whatever is written.
    public static let root = UserID(name: "root", realm: "pam")
}

extension Accounts {
    /// Who would be out if all of these were done.
    ///
    /// - Parameter own: what the app itself enters with.
    public func lockout(by changes: [AccountsChange], entering own: AccessHolder?, now: Date = .now) -> Lockout? {
        if changes.contains(.remove(.root)) { return .root }
        let after = changes.reduce(self) { $0.applying($1) }
        if let own, end(of: own) > now {
            if after.end(of: own) < end(of: own) {
                let account = own.account.map(AccessHolder.user) ?? own
                return after.end(of: account) < end(of: account) ? .ownAccount : .ownToken
            }
            if isAdministrator(own), !after.isAdministrator(own) { return .ownRights }
        }
        return lastAdministration > now && after.lastAdministration < lastAdministration ? .lastAdministrator : nil
    }

    /// How long somebody can still enter and change everything.
    private var lastAdministration: Date { users.map(\.holder).filter(isAdministrator).map(end).max() ?? .distantPast }

    /// Until when somebody can enter.
    private func end(of holder: AccessHolder) -> Date {
        guard let account = users.first(where: { $0.id.description == holder.account }), account.isOn else { return .distantPast }
        let end = account.end ?? .distantFuture
        guard case .token = holder else { return end }
        return token(holder).map { min(end, $0.token.end ?? .distantFuture) } ?? .distantPast
    }
}

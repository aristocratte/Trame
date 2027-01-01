import Observation
import ProxmoxKit
import SwiftUI

/// Who may enter the server and do what, and what is being changed in it.
@Observable
final class AccountsDesk {
    private(set) var accounts: Reading<Accounts> = .pending
    private(set) var pools: Reading<[ResourcePool]> = .pending
    private(set) var realms: Reading<[RealmDefinition]> = .pending
    private(set) var guarded: Reading<[GuardedAccount]> = .pending
    /// What takes a while: « Synchronisation de maison »
    private(set) var work: String?
    /// What is open over the page.
    var sheet: AccountsSheet?
    var refusal: Refusal?
    /// What the app itself enters with.
    let own: AccessHolder
    let session: ServerSession
    /// When the tokens turned off from here were to end.
    private var earlierEnds: [AccessHolder: Date] = [:]
    /// What is being sent.
    private var line: Task<Void, Never>?
    private var link: any AccountsLink { session.link.parts.accounts }

    struct Refusal {
        let reason: String
        /// Where it can be corrected, with all that was typed. `nil` when a part of it is done already.
        let sheet: AccountsSheet?
    }

    init(_ session: ServerSession, own: AccessHolder) { (self.session, self.own) = (session, own) }

    /// Not while something is being changed: what it reads could be older than what is on show.
    func load() async {
        await line?.value
        await read()
    }

    private func read() async {
        async let accounts = Self.read { [link] () async throws(ProxmoxError) in try await link.accounts() }
        async let pools = Self.read { [link] () async throws(ProxmoxError) in try await link.resourcePools() }
        async let realms = Self.read { [link] () async throws(ProxmoxError) in try await link.realms() }
        async let guarded = Self.read { [link] () async throws(ProxmoxError) in try await link.guardedAccounts() }
        let readings = await (accounts, pools, realms, guarded)
        if Task.isCancelled { return }
        withAnimation(Motion.layout) {
            settle(\.accounts, readings.0)
            settle(\.pools, readings.1)
            settle(\.realms, readings.2)
            settle(\.guarded, readings.3)
        }
    }

    /// What was read before is still worth reading, and what is being typed over it is not lost.
    private func settle<Value>(_ part: ReferenceWritableKeyPath<AccountsDesk, Reading<Value>>, _ reading: Reading<Value>) {
        guard case .failed(let reason) = reading, self[keyPath: part].value != nil else { return self[keyPath: part] = reading }
        if refusal == nil { refusal = Refusal(reason: reason, sheet: nil) }
    }

    private nonisolated static func read<Value>(_ request: @Sendable () async throws(ProxmoxError) -> Value) async -> Reading<Value> {
        do { return .ready(try await request()) } catch { return .failed(error.explanation) }
    }

    /// Why it cannot be done from here: somebody would be shut out.
    func obstacle(to changes: [AccountsChange]) -> String? { accounts.value?.lockout(by: changes, entering: own)?.words }

    /// Shows at once, is sent one after the other, and is read again.
    func send(_ changes: [AccountsChange], from sheet: AccountsSheet? = nil) {
        guard let now = accounts.value, obstacle(to: changes) == nil else { return }
        withAnimation(Motion.layout) { accounts = .ready(changes.reduce(now) { $0.applying($1) }) }
        perform { [link] in
            for (index, change) in changes.enumerated() {
                do throws(ProxmoxError) { try await link.change(change) } catch { return Refusal(reason: error.explanation, sheet: index == 0 ? sheet : nil) }
            }
            return nil
        }
    }

    func ask(from sheet: AccountsSheet? = nil, _ request: @escaping (any AccountsLink) async throws(ProxmoxError) -> Void) {
        perform { [link] in
            do throws(ProxmoxError) { try await request(link) } catch { return Refusal(reason: error.explanation, sheet: sheet) }
            return nil
        }
    }

    /// One after the other, in the order in which they were asked for.
    private func perform(_ work: @escaping () async -> Refusal?) {
        refusal = nil
        line = Task { [line] in
            await line?.value
            if let refusal = await work() { withAnimation(Motion.state) { self.refusal = refusal } }
            await read()
        }
    }

    /// Its secret is shown as soon as it is there, whatever becomes of its rights.
    func create(_ draft: TokenDraft) {
        ask(from: .token(draft)) { [weak self] link throws(ProxmoxError) in
            let made = try await link.create(draft.token, for: draft.user)
            self?.sheet = .secret(made, lost: [])
            var lost: [AccessGrant] = []
            for grant in draft.firstGrants { do throws(ProxmoxError) { try await link.change(.give(grant)) } catch { lost.append(grant) } }
            if !lost.isEmpty { self?.sheet = .secret(made, lost: lost) }
        }
    }

    /// Proxmox has no switch for a token: one that is off has come to its end. The end it had before is given back.
    func turn(_ token: AccountToken, of user: UserID, on isOn: Bool) {
        var new = token
        let holder = token.holder(of: user)
        if !isOn { earlierEnds[holder] = token.end }
        new.end = !isOn ? .now : earlierEnds[holder].isOver ? nil : earlierEnds[holder]
        send([.updateToken(new, of: user)])
    }

    func renew(_ token: AccountToken, of user: UserID) {
        let holder = token.holder(of: user)
        guard obstacle(to: [.removeToken(token.id, of: user)]) == nil else { return }
        let grants = accounts.value?.grants.filter { $0.holder == holder } ?? []
        ask { [weak self] link throws(ProxmoxError) in
            let renewed = try await link.renew(token, of: user, holding: grants)
            self?.sheet = .secret(renewed.token, lost: renewed.lost)
        }
    }

    /// Codes on paper are shown as soon as they are made.
    func add(_ draft: FactorDraft) {
        ask(from: .factor(draft)) { [weak self, name = session.name] link throws(ProxmoxError) in
            switch draft.kind {
            case .codes: try await link.add(draft.seed, to: draft.user, on: name, named: draft.name, code: draft.code)
            case .recovery: self?.sheet = .recovery(try await link.makeRecoveryCodes(for: draft.user), of: draft.user)
            }
        }
    }

    /// What a directory would change here, or has changed.
    func report(of realm: RealmDefinition.ID, _ sync: RealmSync, isTrial: Bool) async throws(ProxmoxError) -> RealmSyncReport {
        let task = try await link.synchronise(realm, sync, isTrial: isTrial)
        try await session.end(of: task)
        return RealmSyncReport(log: try await session.link.log(of: task))
    }

    func synchronise(_ realm: RealmDefinition, _ sync: RealmSync) {
        work = "Synchronisation \(realm.id.withDe)"
        perform { [self] in
            defer { work = nil }
            do throws(ProxmoxError) { _ = try await report(of: realm.id, sync, isTrial: false) } catch { return Refusal(reason: error.explanation, sheet: .sync(realm)) }
            return nil
        }
    }
}

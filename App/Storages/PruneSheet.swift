import ProxmoxKit
import SwiftUI

/// Keeps some of the backups of a storage and deletes the others, once it has been seen which.
struct PruneSheet: View {
    let session: ServerSession
    let storage: Storage
    let done: (String?) -> Void

    @State private var retention = Retention([.last: 3])
    @State private var verdicts: Reading<[PruningVerdict]> = .pending

    var body: some View {
        let leaving = verdicts.value?.filter { $0.fate == .remove } ?? []
        SheetFrame(title: "Faire le ménage sur \(storage.name)", symbol: "archivebox", confirmation: leaving.count == 1 ? "Supprimer 1 sauvegarde" : "Supprimer \(leaving.count) sauvegardes", isReady: !leaving.isEmpty, isDangerous: true, width: 600) {
            Task {
                do throws(ProxmoxError) {
                    try await session.end(of: session.link.parts.storages.prune(storage, keeping: retention))
                    done(nil)
                } catch { done(error.explanation) }
                await session.refresh()
            }
        } content: {
            Field(title: "Garder, pour chaque machine") { RetentionField(retention: $retention) }
            ReadingView(reading: verdicts) { verdicts in
                VStack(spacing: 0) {
                    ForEach(verdicts) { verdict in
                        HStack(spacing: 12) {
                            Text(verdict.machine.flatMap { session.snapshot?.machine($0)?.name } ?? verdict.machine.map { "Machine \($0)" } ?? verdict.volume)
                            Text(verdict.createdAt?.precise ?? "").foregroundStyle(Theme.secondary)
                            Spacer(minLength: 12)
                            Text(verdict.words).foregroundStyle(verdict.fate == .remove ? Theme.danger : Theme.secondary)
                        }
                        .font(.text)
                        .monospacedDigit()
                        .lineLimit(1)
                        .foregroundStyle(Theme.ink)
                        .frame(minHeight: 28)
                    }
                }
            }
        }
        .task(id: retention) {
            guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            do throws(ProxmoxError) { verdicts = .ready(try await session.link.parts.storages.pruning(of: storage, keeping: retention)) } catch .cancelled { return } catch { verdicts = .failed(error.explanation) }
        }
    }
}

extension PruningVerdict {
    fileprivate var words: String {
        switch fate {
        case .keep: "Gardée"
        case .remove: "Supprimée"
        case .protected: "Protégée"
        case .renamed: "Laissée"
        }
    }
}

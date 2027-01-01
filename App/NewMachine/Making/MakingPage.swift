import ProxmoxKit
import SwiftUI

/// A machine that is being made: how far it is, and what the server says of it. Once it is there, its own page takes this place.
struct MakingPage: View {
    let session: ServerSession
    let making: Making

    @State private var log: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: making.machine.name, state: state, facts: [making.machine.reference, making.recipe.system?.title].compactMap(\.self)) {
                IconTile(symbol: making.machine.symbol, tint: state.color, side: 42)
            } commands: {
                commands
            }
            VStack(alignment: .leading, spacing: Spacing.block) {
                if let refusal = making.refusal { RefusalNotice(reason: refusal) { making.dismissRefusal() } }
                Block(title: making.title) {
                    VStack(alignment: .leading, spacing: 14) {
                        switch making.stage {
                        case .working, .stopping: WorkStrokes(share: TaskProgress.share(in: log))
                        case .failed(let failure): Explanation(text: failure.reason)
                        case .numberTaken(let number, let other): Explanation(text: "\(other) vient de prendre le numéro \(number).")
                        }
                        if !log.isEmpty {
                            LogText(lines: log)
                                .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
                                .transition(.opacity)
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.page)
            .padding(.top, 14)
            .padding(.bottom, Spacing.page)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .animation(Motion.state, value: making.stage)
        .task(id: making.tasks.last) { await follow() }
    }

    @ViewBuilder private var commands: some View {
        switch making.stage {
        case .working: Button("Arrêter") { session.workshop.stop(making, in: session) }.buttonStyle(.secondary)
        case .stopping: EmptyView()
        case .failed(let failure):
            back
            if failure.mayPass { Button("Réessayer") { session.workshop.proceed(with: making, in: session) }.buttonStyle(.primary) }
        case .numberTaken:
            back
            Button("Continuer avec le \(making.number)") { session.workshop.proceed(with: making, in: session) }.buttonStyle(.primary)
        }
    }

    /// To where it was asked for, with all that was filled in.
    private var back: some View {
        Button(making.isFromForm ? "Modifier" : "Annuler") { session.workshop.giveUp(making) }.buttonStyle(.secondary)
    }

    private var state: (text: String, color: Color) {
        switch making.stage {
        case .working(.fetch, _): ("Téléchargement…", Theme.accent)
        case .working(.make, _): ("\(making.recipe.title)…", Theme.accent)
        case .stopping: ("Arrêt…", Theme.accent)
        case .failed: ("Échec", Theme.danger)
        case .numberTaken: ("En attente", Theme.warning)
        }
    }

    /// The last task, as it writes. What the one before wrote stays until this one has something to say.
    private func follow() async {
        guard let task = making.tasks.last else { return }
        while !Task.isCancelled {
            if let lines = try? await session.link.log(of: task), !lines.isEmpty { log = lines }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

extension Making {
    /// What the server is doing, or was when it failed.
    fileprivate var title: String {
        if case .working(.fetch, _) = stage { return recipe.system.map { "Téléchargement \($0.title.withDe)" } ?? "Téléchargement" }
        return recipe.title
    }

    fileprivate var isFromForm: Bool {
        if case .draft = origin { true } else { false }
    }
}

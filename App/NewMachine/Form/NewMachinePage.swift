import ProxmoxKit
import SwiftUI

/// A machine that is not there yet, set up on pages like those of the others.
struct NewMachinePage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let draft: NewMachine

    @State private var position = ScrollPosition(edge: .top)
    /// Where the bar has just led: it shows for a moment.
    @State private var sought: DraftPlace?
    @State private var holdsRefusedEntry = false
    @State private var lacksAddress = false
    @FocusState private var focus: DraftPlace?
    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight

    private enum Section {
        case essentials, hardware, options

        init(_ tab: MachineTab) {
            self = switch tab {
            case .hardware: .hardware
            case .options: .options
            default: .essentials
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.block) {
                        section
                            .id(Section(navigator.tab))
                            .transition(.opacity)
                    }
                    .padding(.horizontal, Spacing.page)
                    // Room for the bar that floats above the page.
                    .padding(.bottom, 80)
                }
                .scrollIndicators(.never)
                .scrollPosition($position)
                .onChange(of: navigator.tab) { if spotlight.entry == nil, sought == nil { position.scrollTo(edge: .top) } }
                .onChange(of: spotlight.entry) { _, entry in
                    guard let entry else { return }
                    withAnimation(Motion.layout) { proxy.scrollTo(entry, anchor: .center) }
                }
                .onPreferenceChange(RefusedEntry.self) { holdsRefusedEntry = $0 }
                .onPreferenceChange(UnfinishedAddress.self) { lacksAddress = $0 }
            }
            .overlay(alignment: .bottom) { CreationBar(draft: draft, gap: gap, show: { lead(to: $0, in: proxy) }, create: create) }
        }
        .task(id: ObjectIdentifier(draft)) {
            await draft.fillIn(from: session, beside: snapshot)
            if draft.name.isEmpty { focus = .name }
        }
        .onChange(of: draft.node) { before, _ in
            if !before.isEmpty { draft.settle(in: snapshot, on: session.offers[draft.node]) }
        }
    }

    private var header: some View {
        // Its number may still be on its way.
        let reference = Int(draft.number) == nil ? (draft.kind == .container ? "Conteneur" : "Machine virtuelle") : draft.machine.reference
        return PageHeader(title: draft.machine.name, state: nil, facts: [reference, draft.source?.title].compactMap(\.self)) {
            IconTile(symbol: draft.machine.symbol, side: 42)
        } commands: {
            EmptyView()
        }
    }

    @ViewBuilder private var section: some View {
        switch Section(navigator.tab) {
        case .essentials: EssentialsPage(session: session, snapshot: snapshot, draft: draft, sought: sought, focus: $focus)
        case .hardware: HardwarePage(session: session, snapshot: snapshot, machine: draft.machine, file: draft.file)
        case .options: OptionsPage(session: session, snapshot: snapshot, machine: draft.machine, file: draft.file)
        }
    }

    private var gap: DraftGap? {
        if let lack = draft.lack(beside: snapshot.machines) { return DraftGap(words: lack.words, place: lack.place) }
        if lacksAddress { return DraftGap(words: "L’adresse n’est pas complète", place: Section(navigator.tab) == .essentials ? .address : nil) }
        return holdsRefusedEntry ? DraftGap(words: "Un champ est à corriger", place: nil) : nil
    }

    private func lead(to place: DraftPlace, in proxy: ScrollViewProxy) {
        let isElsewhere = Section(navigator.tab) != .essentials
        sought = place
        navigator.openNewMachine()
        Task {
            // The section has to be there to be scrolled.
            if isElsewhere { try? await Task.sleep(for: .milliseconds(120)) }
            withAnimation(Motion.layout) { proxy.scrollTo(place, anchor: .center) }
            focus = place
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(Motion.layout) { if sought == place { sought = nil } }
        }
    }

    private func create() {
        guard gap == nil else { return }
        if draft.kind == .container { KeysOfLastTime().keep(draft.keys) }
        session.workshop.makeDraft(in: session, followedBy: navigator)
    }
}

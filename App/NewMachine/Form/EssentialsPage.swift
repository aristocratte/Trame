import ProxmoxKit
import SwiftUI

/// All that a new machine needs, on one page. The rest is on the same pages as for one that exists.
struct EssentialsPage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let draft: NewMachine
    /// Where one has just been led to.
    let sought: DraftPlace?
    @FocusState.Binding var focus: DraftPlace?

    var body: some View {
        SystemChoiceBlock(session: session, snapshot: snapshot, draft: draft)
            .place(.system, sought: sought)
        IdentityBlock(snapshot: snapshot, draft: draft, focus: $focus)
        level {
            ProcessorTile(snapshot: snapshot, draft: draft)
            MemoryTile(snapshot: snapshot, draft: draft)
            DiskTile(snapshot: snapshot, draft: draft).place(.disk, sought: sought)
        }
        level {
            NetworkEssentials(bridges: session.offers[draft.node]?.bridges, draft: draft, focus: $focus)
            StartEssentials(draft: draft)
        }
    }

    /// Side by side, all as tall as the tallest.
    private func level(@ViewBuilder _ parts: () -> some View) -> some View {
        HStack(alignment: .top, spacing: Spacing.block) { parts() }.fixedSize(horizontal: false, vertical: true)
    }
}

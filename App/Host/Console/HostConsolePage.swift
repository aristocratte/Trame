import ProxmoxKit
import SwiftUI

/// The shell of the server itself, with all the height there is.
struct HostConsolePage: View {
    let host: Host
    @Environment(Consoles.self) private var consoles

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HostHeader(section: .console, host: host) { EmptyView() }
            HostTerminal(session: host.session, shell: consoles.shell(of: host.id, on: host.session.id))
                .padding(.horizontal, Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 8)
        }
    }
}

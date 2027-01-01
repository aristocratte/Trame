import SwiftUI

/// Shows the screen as large as it fits, keeps its proportions, and takes the keyboard and the pointer for it.
public struct RemoteScreenView: View {
    private let screen: RemoteScreen

    public init(_ screen: RemoteScreen) { self.screen = screen }

    public var body: some View { Surface(screen: screen) }
}

private struct Surface: NSViewRepresentable {
    let screen: RemoteScreen

    func makeNSView(context: Context) -> ScreenSurface { ScreenSurface(screen) }
    func updateNSView(_ surface: ScreenSurface, context: Context) { surface.screen = screen }
}

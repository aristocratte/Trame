// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RemoteScreenKit",
    platforms: [.macOS(.v26)],
    products: [.library(name: "RemoteScreenKit", targets: ["RemoteScreenKit"])],
    targets: [
        // An async function stays on the actor that calls it: the picture and its decoders never leave the conversation.
        .target(name: "RemoteScreenKit", swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]),
        .testTarget(name: "RemoteScreenKitTests", dependencies: ["RemoteScreenKit"], swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]),
    ]
)

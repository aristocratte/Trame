// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TerminalKit",
    platforms: [.macOS(.v26)],
    products: [.library(name: "TerminalKit", targets: ["TerminalKit"])],
    targets: [
        .target(name: "TerminalKit"),
        .testTarget(name: "TerminalKitTests", dependencies: ["TerminalKit"], resources: [.copy("Tapes")]),
    ]
)

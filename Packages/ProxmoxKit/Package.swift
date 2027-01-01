// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ProxmoxKit",
    platforms: [.macOS(.v26)],
    products: [.library(name: "ProxmoxKit", targets: ["ProxmoxKit"])],
    targets: [
        .target(name: "ProxmoxKit"),
        .testTarget(name: "ProxmoxKitTests", dependencies: ["ProxmoxKit"]),
    ]
)

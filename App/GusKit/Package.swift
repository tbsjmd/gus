// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GusKit",
    platforms: [.macOS(.v15)],
    products: [.library(name: "GusKit", targets: ["GusKit"])],
    targets: [
        .target(name: "GusKit"),
        .testTarget(name: "GusKitTests", dependencies: ["GusKit"]),
    ]
)

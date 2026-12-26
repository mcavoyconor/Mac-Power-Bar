// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PowerWidget",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "PowerWidget"),
        .testTarget(name: "PowerWidgetTests", dependencies: ["PowerWidget"])
    ]
)

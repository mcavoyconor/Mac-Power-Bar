// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PowerBar",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "PowerBar"),
        .testTarget(name: "PowerBarTests", dependencies: ["PowerBar"])
    ]
)

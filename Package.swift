// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Notch",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "NotchCore"),
        .executableTarget(name: "NotchApp", dependencies: ["NotchCore"]),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"], resources: [.copy("Fixtures")]),
    ]
)

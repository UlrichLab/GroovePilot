// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "GroovePilot", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GroovePilotCore"),
        .executableTarget(name: "GroovePilot", dependencies: ["GroovePilotCore"]),
        .testTarget(name: "GroovePilotCoreTests", dependencies: ["GroovePilotCore"]),
    ])

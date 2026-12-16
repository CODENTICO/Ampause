// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ampause",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "PowerKit"),
        .target(name: "SMCBridge", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "PowerSystem", dependencies: ["PowerKit", "SMCBridge"]),
        .executableTarget(
            name: "Ampause",
            dependencies: ["PowerKit", "PowerSystem"],
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "PowerControl", dependencies: ["PowerKit", "PowerSystem"]),
        .testTarget(name: "AmpauseTests", dependencies: ["Ampause", "PowerKit", "PowerSystem"]),
    ]
)

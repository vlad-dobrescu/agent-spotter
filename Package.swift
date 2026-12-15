// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "agent-spotter",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SpotterCore", targets: ["SpotterCore"]),
        .executable(name: "SpotterMenuBar", targets: ["SpotterMenuBar"]),
        .library(name: "SpotterCapture", targets: ["SpotterCapture"]),
        .executable(name: "spotter", targets: ["spotter"]),
    ],
    dependencies: [
        // CLI parsing only. CLI argument parsing only.
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0")
    ],
    targets: [
        // Pure logic: event model, manifest, replay. No OS calls.
        .target(name: "SpotterCore"),
        // macOS adapters: event tap, permissions, process/environment probes.
        .target(
            name: "SpotterCapture", dependencies: ["SpotterCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "spotter",
            dependencies: [
                "SpotterCore", "SpotterCapture",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Menu-bar app. Assemble the .app with Scripts/make-app.sh.
        .executableTarget(
            name: "SpotterMenuBar",
            dependencies: ["SpotterCore", "SpotterCapture"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Dev/test tool: posts harmless synthetic input for integration tests.
        .executableTarget(
            name: "spotter-synth",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SpotterCoreTests",
            dependencies: ["SpotterCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)

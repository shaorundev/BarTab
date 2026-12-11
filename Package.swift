// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "UsageBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "UsageBar", targets: ["UsageBar"]),
        .library(name: "UsageCore", targets: ["UsageCore"]),
    ],
    targets: [
        // Parsing, storage and pricing. No UI, no third-party dependencies.
        .target(
            name: "UsageCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        // The menu bar app.
        .executableTarget(
            name: "UsageBar",
            dependencies: ["UsageCore"]
        ),
        .testTarget(
            name: "UsageCoreTests",
            dependencies: ["UsageCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)

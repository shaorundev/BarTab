// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "BarTab",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "BarTab", targets: ["BarTab"]),
        .library(name: "BarTabCore", targets: ["BarTabCore"]),
    ],
    targets: [
        // Parsing, storage and pricing. No UI, no third-party dependencies.
        .target(
            name: "BarTabCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        // The menu bar app.
        .executableTarget(
            name: "BarTab",
            dependencies: ["BarTabCore"]
        ),
        .testTarget(
            name: "BarTabCoreTests",
            dependencies: ["BarTabCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)

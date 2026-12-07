// swift-tools-version:6.0
// Swift language mode is fixed at 6 (strict concurrency). Do not change it (docs/intend.md §7.4).
import PackageDescription

let package = Package(
    name: "previewPlus",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "previewPlus", targets: ["PreviewPlusApp"]),
        .executable(name: "pp-snapshot", targets: ["PPSnapshot"]),
        .executable(name: "pp-check", targets: ["PPCheck"]),
    ],
    targets: [
        // Nearly all code lives here.
        .target(name: "PreviewPlusCore"),
        // Thin app entry point.
        .executableTarget(name: "PreviewPlusApp", dependencies: ["PreviewPlusCore"]),
        // CLI that renders a document to PNG in light and dark mode (docs/intend.md §7.2).
        .executableTarget(name: "PPSnapshot", dependencies: ["PreviewPlusCore"]),
        // End-to-end checks that need a real web view and run loop, which `swift test` cannot host.
        .executableTarget(name: "PPCheck", dependencies: ["PreviewPlusCore"]),
        .testTarget(name: "PreviewPlusCoreTests", dependencies: ["PreviewPlusCore"]),
    ],
    swiftLanguageModes: [.v6]
)

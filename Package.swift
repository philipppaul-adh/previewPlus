// swift-tools-version:6.0
// Swift language mode is fixed at 6 (strict concurrency). Do not change it (docs/intend.md §7.4).
import PackageDescription
import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path

let package = Package(
    name: "previewPlus",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "previewPlus", targets: ["PreviewPlusApp"]),
        .executable(name: "pp-snapshot", targets: ["PPSnapshot"]),
        .executable(name: "pp-check", targets: ["PPCheck"]),
        // Quick Look preview extension; scripts/build-app.sh wraps it in Contents/PlugIns/*.appex.
        .executable(name: "previewPlusQuickLook", targets: ["PreviewPlusQuickLook"]),
    ],
    targets: [
        // Nearly all code lives here.
        .target(name: "PreviewPlusCore"),
        // Thin app entry point.
        .executableTarget(name: "PreviewPlusApp", dependencies: ["PreviewPlusCore"]),
        // CLI that renders a document to PNG in light and dark mode (docs/intend.md §7.2).
        .executableTarget(name: "PPSnapshot", dependencies: ["PreviewPlusCore"]),
        // End-to-end checks that need a real web view and run loop, which `swift test` cannot host.
        // It embeds the app's Info.plist template, so NSDocumentController sees the real document
        // types and the checks exercise AppKit's type mapping (R1, R2). The placeholders stay
        // as they are; they only name things (bundle id "@BUNDLE_ID@").
        .executableTarget(
            name: "PPCheck",
            dependencies: ["PreviewPlusCore"],
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                "-Xlinker", "\(root)/Resources/Info.plist.in",
            ])]
        ),
        .testTarget(name: "PreviewPlusCoreTests", dependencies: ["PreviewPlusCore"]),
        // Quick Look extension: rendering in JavaScriptCore, kept apart from PreviewPlusCore
        // (AppKit, WebKit) so the extension stays small and uses only extension-safe API.
        .target(
            name: "PreviewPlusQuickLookCore",
            swiftSettings: [.unsafeFlags(["-application-extension"])]
        ),
        // The extension binary. Its entry point is NSExtensionMain, as Xcode links app extensions.
        .executableTarget(
            name: "PreviewPlusQuickLook",
            dependencies: ["PreviewPlusQuickLookCore"],
            swiftSettings: [.unsafeFlags(["-application-extension"])],
            linkerSettings: [
                .linkedFramework("QuickLookUI"),
                .unsafeFlags([
                    "-Xlinker", "-e", "-Xlinker", "_NSExtensionMain",
                    "-Xlinker", "-application_extension",
                ]),
            ]
        ),
        .testTarget(name: "PreviewPlusQuickLookTests", dependencies: ["PreviewPlusQuickLookCore"]),
    ],
    swiftLanguageModes: [.v6]
)

import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import PreviewPlusCore

/// The Info.plist template, which build-app.sh fills in. Placeholders sit inside strings, so it
/// parses as it is.
func infoPlistTemplate() throws -> [String: Any] {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/Info.plist.in")
    let data = try Data(contentsOf: url)
    return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
}

/// R1: the claims in Info.plist must match the renderers, so a new format cannot be half added.
@Suite struct InfoPlistTests {
    let plist: [String: Any]
    let documentTypes: [[String: Any]]

    init() throws {
        plist = try infoPlistTemplate()
        documentTypes = try #require(plist["CFBundleDocumentTypes"] as? [[String: Any]])
    }

    @Test func everyClaimIsViewerOnlyAndUsesTheDocumentClass() {
        #expect(!documentTypes.isEmpty)
        for entry in documentTypes {
            #expect(entry["CFBundleTypeRole"] as? String == "Viewer", "an Editor role would enable New and the tab bar's +")
            #expect(entry["NSDocumentClass"] as? String == NSStringFromClass(ViewerDocument.self))
        }
    }

    @Test func claimsCoverEveryRendererTypeAndExtension() {
        let claimedTypes = Set(documentTypes.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] })
        let claimedExtensions = Set(documentTypes.flatMap { $0["CFBundleTypeExtensions"] as? [String] ?? [] })
        let imported = plist["UTImportedTypeDeclarations"] as? [[String: Any]] ?? []
        func tags(of identifier: String) -> Set<String> {
            let declaration = imported.first { $0["UTTypeIdentifier"] as? String == identifier }
            let spec = declaration?["UTTypeTagSpecification"] as? [String: Any]
            return Set(spec?["public.filename-extension"] as? [String] ?? [])
        }
        for renderer in RendererRegistry.all {
            for type in renderer.contentTypes {
                #expect(claimedTypes.contains(type.identifier), "\(type.identifier) is not claimed")
            }
            let viaTypes = claimedTypes.reduce(into: Set<String>()) { $0.formUnion(tags(of: $1)) }
            for ext in renderer.fileExtensions {
                #expect(claimedExtensions.contains(ext) || viaTypes.contains(ext), ".\(ext) is not claimed")
            }
        }
        // md and markdown come through the type; the others by extension, since the system's own
        // declaration of the Markdown type may not list them.
        #expect(claimedExtensions == Set(MarkdownRenderer.fileExtensions).subtracting(["md", "markdown"]))
        #expect(tags(of: "net.daringfireball.markdown") == Set(MarkdownRenderer.fileExtensions))
    }

    @Test func claimsNothingBroader() {
        let claimed = Set(documentTypes.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] })
        #expect(claimed.isDisjoint(with: ["public.plain-text", "public.text", "public.data", "public.item",
                                          "public.content", "public.folder"]))
    }

    /// R3: installing must not take over a file type, so no claim may win on rank alone (see the
    /// comment in Info.plist.in). Make Default pins the types instead.
    @Test func everyClaimIsAlternate() {
        for entry in documentTypes {
            #expect(entry["LSHandlerRank"] as? String == "Alternate", "\(entry["CFBundleTypeName"] ?? "?")")
        }
    }
}

/// R3: what Make Default pins, and how it handles the answers macOS gives.
@Suite @MainActor struct DefaultAppTests {
    @Test func pinsTheMarkdownTypeAndTheTypeOfEveryOtherExtension() {
        let types = DefaultAppHandler.defaultTypes(for: MarkdownRenderer.self)
        #expect(types.first?.identifier == "net.daringfireball.markdown")
        #expect(Set(types.map(\.identifier)).count == types.count, "no duplicates")
        for ext in MarkdownRenderer.fileExtensions {
            let type = UTType(filenameExtension: ext)!
            #expect(types.contains { type.conforms(to: $0) }, ".\(ext) (\(type.identifier)) is not covered")
        }
        // .md resolves to the Markdown type itself, so it adds nothing of its own.
        let md = UTType(filenameExtension: "md")!
        if md.conforms(to: MarkdownRenderer.contentTypes[0]) {
            #expect(!types.dropFirst().contains(md))
        }
    }

    @Test func confirmationListsEveryExtension() {
        let list = DefaultAppHandler.extensionList(for: MarkdownRenderer.self)
        for ext in MarkdownRenderer.fileExtensions { #expect(list.contains(".\(ext)")) }
    }

    @Test func installedLocations() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(DefaultAppHandler.isInstalledLocation(URL(fileURLWithPath: "/Applications/previewPlus.app"), home: home))
        #expect(DefaultAppHandler.isInstalledLocation(URL(fileURLWithPath: "/Users/someone/Applications/previewPlus.app"), home: home))
        #expect(!DefaultAppHandler.isInstalledLocation(URL(fileURLWithPath: "/Users/someone/src/build/app.noindex/previewPlus.app"), home: home))
        #expect(!DefaultAppHandler.isInstalledLocation(URL(fileURLWithPath: "/Volumes/previewPlus/previewPlus.app"), home: home))
        #expect(!DefaultAppHandler.isInstalledLocation(URL(fileURLWithPath: "/ApplicationsX/previewPlus.app"), home: home))
    }

    @Test func setsEveryTypeAndCarriesOnAfterAFailure() async {
        let types = DefaultAppHandler.defaultTypes(for: MarkdownRenderer.self) + [UTType.plainText]
        var calls: [String] = []
        let outcome = await DefaultAppHandler.makeDefault(types, app: URL(fileURLWithPath: "/Applications/x.app")) { _, type in
            calls.append(type.identifier)
            if type == types[0] { throw CocoaError(.fileWriteUnknown) }
        }
        #expect(calls == types.map(\.identifier))
        #expect(outcome.failures.count == 1 && outcome.set.count == types.count - 1 && !outcome.cancelled)
        let text = DefaultAppHandler.failureText(outcome.failures, tried: types.count, renderer: MarkdownRenderer.self, appName: "previewPlus")
        #expect(text?.details.contains(CocoaError(.fileWriteUnknown).localizedDescription) == true, "the reason is shown")
        #expect(text?.message.contains("some") == true)
        let all = DefaultAppHandler.failureText(outcome.failures, tried: 1, renderer: MarkdownRenderer.self, appName: "previewPlus")
        #expect(all?.message.contains("any Markdown files") == true, "says so when every type failed")
    }

    @Test func aDeclineStopsWithoutAnError() async {
        let types = DefaultAppHandler.defaultTypes(for: MarkdownRenderer.self) + [UTType.plainText]
        for decline in [CocoaError(.userCancelled) as any Error, NSError(domain: NSOSStatusErrorDomain, code: -128)] {
            var calls = 0
            let outcome = await DefaultAppHandler.makeDefault(types, app: URL(fileURLWithPath: "/Applications/x.app")) { _, _ in
                calls += 1
                throw decline
            }
            #expect(calls == 1 && outcome.cancelled && outcome.failures.isEmpty)
            #expect(DefaultAppHandler.failureText(outcome.failures, tried: types.count, renderer: MarkdownRenderer.self, appName: "x") == nil)
        }
    }
}

/// R4: an unreadable file is refused at open, with AppKit's own alert.
@Suite @MainActor struct ReadOnlyDocumentTests {
    @Test func unreadableFileIsRefused() throws {
        guard getuid() != 0 else { return } // root reads anything
        let file = try makeTempDir().appendingPathComponent("secret.md")
        try Data("# x\n".utf8).write(to: file)
        chmod(file.path, 0)
        defer { chmod(file.path, 0o644) }
        let error = #expect(throws: CocoaError.self) {
            _ = try ViewerDocument(contentsOf: file, ofType: "net.daringfireball.markdown")
        }
        #expect(error?.code == .fileReadNoPermission)
    }

    @Test func extensionTypeNameOpens() throws {
        let dir = try makeTempDir()
        for ext in ["mdown", "mkd", "mkdn"] {
            let file = dir.appendingPathComponent("x.\(ext)")
            try Data("# x\n".utf8).write(to: file)
            _ = try ViewerDocument(contentsOf: file, ofType: "Markdown (other extensions)")
        }
        let text = dir.appendingPathComponent("x.txt")
        try Data("x".utf8).write(to: text)
        #expect(throws: (any Error).self) { _ = try ViewerDocument(contentsOf: text, ofType: "Markdown (other extensions)") }
    }
}

/// R4, R5: the menus offer nothing that writes, and keep what AppKit needs for Open Recent and
/// window tabs.
@Suite @MainActor struct MenuTests {
    @Test func menusFitAReadOnlyDocumentApp() {
        _ = NSApplication.shared
        let menu = MainMenu.build(appDelegate: AppDelegate())
        func items(_ menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) }
        }
        let actions = Set(items(menu).compactMap { $0.action.map(NSStringFromSelector) })
        let writing = ["newDocument:", "saveDocument:", "saveDocumentAs:", "saveDocumentTo:", "duplicateDocument:",
                       "renameDocument:", "moveDocument:", "revertDocumentToSaved:", "lockDocument:",
                       "unlockDocument:", "browseDocumentVersions:", "saveAllDocuments:"]
        #expect(actions.isDisjoint(with: writing), "\(actions.intersection(writing))")
        // AppKit puts File > Open Recent after the item whose action is openDocument:.
        let file = menu.items.first { $0.title == "File" }?.submenu
        #expect(file?.items.contains { $0.action == #selector(NSDocumentController.openDocument(_:)) } == true)
        // Window > Merge All Windows and the tab commands appear only in the windows menu.
        #expect(NSApp.windowsMenu != nil && NSApp.windowsMenu === menu.items.first { $0.title == "Window" }?.submenu)
    }
}

/// R3: only DefaultAppHandler may change a default handler, and only after confirming.
@Suite struct NoSilentDefaultChangeTests {
    @Test func onlyTheHandlerCallsALaunchServicesSetter() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let setters = ["setDefaultApplication", "LSSetDefaultRoleHandler", "LSSetDefaultHandlerForURLScheme"]
        let offenders = try files.filter { file in
            let text = try String(contentsOf: file, encoding: .utf8)
            return setters.contains { text.contains($0) } && file.lastPathComponent != "DefaultAppHandler.swift"
        }
        #expect(offenders.isEmpty, "\(offenders.map(\.lastPathComponent))")
    }
}

import Foundation
import Testing
import UniformTypeIdentifiers
@testable import PreviewPlusCore

/// A fresh temporary folder per test.
func makeTempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("pp-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.resolvingSymlinksInPath()
}

@Suite struct ResourcePolicyTests {
    let root: URL
    let outside: URL

    init() throws {
        let base = try makeTempDir()
        root = base.appendingPathComponent("docs", isDirectory: true)
        outside = base.appendingPathComponent("secret", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: root.appendingPathComponent("img"), withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: root.appendingPathComponent("img/a.png"))
        try Data("x".utf8).write(to: root.appendingPathComponent("notes.txt"))
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: outside.appendingPathComponent("b.png"))
        try fm.createSymbolicLink(at: root.appendingPathComponent("link.png"),
                                  withDestinationURL: outside.appendingPathComponent("b.png"))
    }

    func resolve(_ path: String) -> URL? {
        ResourcePolicy.resolve(relativePath: path, root: root, allowedTypes: [.image])
    }

    @Test func servesImageInsideRoot() {
        #expect(resolve("img/a.png")?.lastPathComponent == "a.png")
        #expect(resolve("img/../img/a.png") != nil)
    }

    @Test func refusesTraversalOutsideRoot() {
        #expect(resolve("../secret/b.png") == nil)
        #expect(resolve("img/../../secret/b.png") == nil)
    }

    @Test func refusesAbsoluteAndEmptyPaths() {
        #expect(resolve("/etc/hosts") == nil)
        #expect(resolve("") == nil)
    }

    @Test func refusesSymlinkPointingOutside() {
        #expect(resolve("link.png") == nil)
    }

    @Test func refusesNonImages() {
        #expect(resolve("notes.txt") == nil)
    }

    @Test func refusesDirectoriesAndMissingFiles() {
        #expect(resolve("img") == nil)
        #expect(resolve("img/missing.png") == nil)
    }
}

@Suite struct TextDecodingTests {
    @Test func decodesUTF8AndStripsBOM() {
        #expect(TextDecoding.decode(Data([0xEF, 0xBB, 0xBF]) + Data("# Hi ✓".utf8)) == "# Hi ✓")
    }

    @Test func decodesUTF16WithBOM() {
        let data = "# Grüße".data(using: .utf16)!  // includes a BOM
        #expect(TextDecoding.decode(data) == "# Grüße")
    }

    @Test func fallsBackForInvalidUTF8() {
        // "café" in Windows-1252
        #expect(TextDecoding.decode(Data([0x63, 0x61, 0x66, 0xE9])) == "café")
    }
}

@Suite @MainActor struct RendererRegistryTests {
    @Test func picksMarkdownForMarkdownType() {
        #expect(RendererRegistry.rendererType(forTypeName: "net.daringfireball.markdown") == MarkdownRenderer.self)
    }

    @Test func picksMarkdownByExtension() throws {
        let dir = try makeTempDir()
        for ext in ["md", "markdown", "mdown", "mkd", "mkdn", "MD"] {
            let file = dir.appendingPathComponent("a.\(ext)")
            try Data("# a".utf8).write(to: file)
            #expect(RendererRegistry.rendererType(forFile: file) == MarkdownRenderer.self, "extension \(ext)")
        }
    }

    @Test func noRendererForUnknownTypes() {
        #expect(RendererRegistry.rendererType(forTypeName: "public.jpeg") == nil)
    }
}

@Suite @MainActor struct LinkRouterTests {
    let dir: URL
    let doc: URL

    init() throws {
        dir = try makeTempDir()
        doc = dir.appendingPathComponent("README.md")
        try Data("# r".utf8).write(to: doc)
        try Data("# o".utf8).write(to: dir.appendingPathComponent("other.md"))
        try Data("#!/bin/sh".utf8).write(to: dir.appendingPathComponent("run.command"))
    }

    @Test func webLinksGoToBrowser() {
        let url = URL(string: "https://example.com/a")!
        #expect(LinkRouter.destination(forHref: "https://example.com/a", documentURL: doc) == .external(url))
    }

    @Test func fragmentsStayInPage() {
        #expect(LinkRouter.destination(forHref: "#intro", documentURL: doc) == .ignore)
    }

    @Test func dangerousSchemesAreIgnored() {
        for href in ["javascript:alert(1)", "file:///etc/passwd", "data:text/html,x", "vbscript:x", "viewer://document"] {
            #expect(LinkRouter.destination(forHref: href, documentURL: doc) == .ignore, "\(href)")
        }
    }

    @Test func markdownLinksOpenInApp() {
        let expected = dir.appendingPathComponent("other.md").standardizedFileURL
        #expect(LinkRouter.destination(forHref: "other.md#part", documentURL: doc) == .document(expected))
    }

    @Test func otherLocalFilesAreRevealedNotRun() {
        let expected = dir.appendingPathComponent("run.command").standardizedFileURL
        #expect(LinkRouter.destination(forHref: "run.command", documentURL: doc) == .reveal(expected))
    }

    @Test func missingFilesAreIgnored() {
        #expect(LinkRouter.destination(forHref: "nope.md", documentURL: doc) == .ignore)
    }
}

@Suite @MainActor struct FileWatcherTests {
    func waitFor(_ condition: () -> Bool, timeout: TimeInterval = 3) async -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func reportsInPlaceWrites() async throws {
        let file = try makeTempDir().appendingPathComponent("a.md")
        try Data("one".utf8).write(to: file)
        var changes = 0
        let watcher = FileWatcher(currentURL: { file }, onChange: { changes += 1 })
        watcher.start()
        defer { watcher.stop() }

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(" two".utf8))
        try handle.close()
        #expect(await waitFor { changes >= 1 })
    }

    @Test func survivesAtomicReplace() async throws {
        let file = try makeTempDir().appendingPathComponent("a.md")
        try Data("one".utf8).write(to: file)
        var changes = 0
        let watcher = FileWatcher(currentURL: { file }, onChange: { changes += 1 })
        watcher.start()
        defer { watcher.stop() }

        try Data("two".utf8).write(to: file, options: .atomic)
        #expect(await waitFor { changes >= 1 })

        // The watcher must now follow the new file, not the replaced one.
        let before = changes
        try await Task.sleep(for: .milliseconds(300))
        try Data("three".utf8).write(to: file, options: .atomic)
        #expect(await waitFor { changes > before })
    }
}
